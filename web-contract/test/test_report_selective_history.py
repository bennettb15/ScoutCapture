import hashlib
import importlib.util
import json
import tempfile
from types import SimpleNamespace
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
MODULE_PATH = ROOT / 'report-input' / 'report_input_phase1.py'
spec = importlib.util.spec_from_file_location('report_input_phase1', MODULE_PATH)
report_input = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = report_input
spec.loader.exec_module(report_input)
RENDERER_PATH = ROOT / 'report-renderer' / 'report_renderer_phase2b.py'
renderer_spec = importlib.util.spec_from_file_location('report_renderer_phase2b', RENDERER_PATH)
report_renderer = importlib.util.module_from_spec(renderer_spec)
sys.modules[renderer_spec.name] = report_renderer
renderer_spec.loader.exec_module(report_renderer)
MEDIA_PATH = ROOT / 'report-media' / 'report_media_phase2a.py'
media_spec = importlib.util.spec_from_file_location('report_media_phase2a', MEDIA_PATH)
report_media = importlib.util.module_from_spec(media_spec)
sys.modules[media_spec.name] = report_media
media_spec.loader.exec_module(report_media)

ORG = 'org-a'
PROPERTY = 'property-a'


def source(name, day, kind, shots, issues=None, guided=None, property_id=PROPERTY, org_id=ORG):
    sid = f'session-{name}'
    metadata = {
        'sessionID': sid, 'propertyID': property_id, 'orgID': org_id,
        'sessionType': kind, 'startedAt': f'2026-10-{day:02d}T10:00:00Z',
        'endedAt': f'2026-10-{day:02d}T11:00:00Z', 'shots': shots,
        'issues': issues or [], 'guidedShots': guided or [],
    }
    return {
        'row': {'id': f'snapshot-{name}', 'session_id': sid, 'org_id': org_id,
                'property_id': property_id, 'snapshot_kind': 'completed',
                'session_status': 'completed', 'is_sealed': True,
                'created_at': f'2026-10-{day:02d}T12:00:00Z'},
        'payload': {'rawSessionJSON': json.dumps(metadata)},
        'metadata': metadata, 'session_type': kind,
        'started': report_input.parse_date(metadata['startedAt']),
    }


def shot(i, name, day, guided=False, status='active', kind='captured'):
    return {'shotID': f'photo-{i}-{name}', 'issueID': f'issue-{i}',
            'sessionID': f'session-{name}', 'createdAt': f'2026-10-{day:02d}T10:30:00Z',
            'building': 'B1', 'elevation': 'North', 'detailType': 'Overview',
            'angleIndex': i, 'isGuided': guided, 'isFlagged': True,
            'issueStatus': status, 'captureKind': kind, 'priority': 'high',
            'originalFilename': f'{i}-{name}.jpg',
            'storagePath': f'sessions/session-{name}/shots/photo-{i}-{name}/{i}-{name}.jpg'}


def issue(i, status='active'):
    return {'issueID': f'issue-{i}', 'issueStatus': status,
            'currentReason': f'Observation {i}'}


class Storage:
    def exists(self, bucket, path):
        return bool(path)


class SelectiveHistoryTests(unittest.TestCase):
    def setUp(self):
        self.baseline = source('full', 1, 'full_documentation',
                               [shot(i, 'full', 1, guided=True) for i in range(8)],
                               [issue(i) for i in range(8)],
                               [{'id': f'guided-{i}'} for i in range(8)])
        self.visit1 = source('visit1', 2, 'punchlist_visit',
                             [shot(0, 'visit1', 2, kind='follow_up_capture')], [issue(0)])
        self.visit2 = source('visit2', 3, 'punchlist_visit',
                             [shot(1, 'visit2', 3, kind='follow_up_capture')], [issue(1)])

    def test_original_overview_remains_cover_without_reentering_report_body(self):
        original = shot(1, 'original', 1, guided=True)
        original.update(issueID=None, isFlagged=False)
        first = source('original', 1, 'full_documentation', [original])
        newer = shot(3, 'newer', 2, guided=True)
        newer.update(issueID=None, isFlagged=False)
        baseline = source('newer', 2, 'full_documentation', [newer])
        follow = source('follow', 3, 'full_documentation', [])
        follow['metadata']['fullDocumentationMode'] = 'follow_up'

        result = report_input.compose_punchlist_history([first, baseline, follow], Storage())
        self.assertEqual([s['shot_id'] for s in result['cover_shots']], ['photo-1-original'])
        self.assertEqual([s['shot_id'] for s in result['shots']], ['photo-3-newer'])
        self.assertEqual([e['shot_id'] for e in result['entries'] if e['kind'] == 'photo'], ['photo-3-newer'])

        validation = {'session_id': 'session-follow', 'inputs': {
            'session': {'session_id': 'session-follow'},
            'ordered_shots': result['shots'], 'cover_shots': result['cover_shots'],
        }}
        media_items = report_media.current_media_items(validation)
        self.assertEqual([(item.shot_id, item.role) for item in media_items],
                         [('photo-3-newer', 'current'), ('photo-1-original', 'cover')])
        lookup = report_renderer.media_lookup({'items': [
            {'role': item.role, 'shot_id': item.shot_id,
             'temporary_prepared_path': f'/{item.shot_id}.jpg'} for item in media_items
        ]})
        self.assertEqual(report_renderer.cover_photo_entry(validation, lookup)['shot_id'], 'photo-1-original')

        class MissingOriginal(Storage):
            def exists(self, bucket, path):
                return 'photo-1-original' not in (path or '')

        missing = report_input.compose_punchlist_history([first, baseline, follow], MissingOriginal())
        self.assertEqual(missing['cover_shots'], [])

    def test_follow_up_retirement_and_restore_of_prior_guided_photo(self):
        guided_photo = {
            'shotID': 'guided-original', 'sessionID': 'session-first',
            'createdAt': '2026-10-01T10:30:00Z', 'building': 'B1',
            'elevation': 'N', 'detailType': 'Overview', 'angleIndex': 1,
            'isGuided': True, 'isFlagged': False,
            'storagePath': 'sessions/session-first/shots/guided-original/original.jpg',
        }
        first = source('first', 1, 'full_documentation', [guided_photo])
        retirement = source('retirement', 2, 'full_documentation', [], guided=[{
            'id': 'guided-original', 'building': 'B1', 'targetElevation': 'N',
            'detailType': 'Overview', 'angleIndex': 1, 'status': 'retired',
            'isRetired': True, 'retiredAt': '2026-10-02T10:30:00Z',
            'lifecycleInSessionID': 'session-retirement',
        }])
        retirement['metadata']['fullDocumentationMode'] = 'follow_up'
        retired = report_input.compose_punchlist_history([first, retirement], Storage())
        self.assertFalse(any(entry.get('shot_id') == 'guided-original' for entry in retired['entries']))
        self.assertEqual(retired['guided']['retired_note_count'], 1)

        restoration = source('restoration', 3, 'full_documentation', [], guided=[{
            'id': 'guided-original', 'building': 'B1', 'targetElevation': 'N',
            'detailType': 'Overview', 'angleIndex': 1, 'status': 'active',
            'isRetired': False, 'lifecycleInSessionID': 'session-restoration',
        }])
        restoration['metadata']['fullDocumentationMode'] = 'follow_up'
        restored = report_input.compose_punchlist_history([first, retirement, restoration], Storage())
        self.assertTrue(any(entry.get('shot_id') == 'guided-original' for entry in restored['entries']))
        self.assertEqual(restored['guided']['retired_note_count'], 0)

    def test_original_and_updated_reasons_survive_selective_composition(self):
        self.visit1['metadata']['issues'][0]['currentReason']='Updated observation'
        result=report_input.compose_punchlist_history([self.baseline,self.visit1],Storage())
        current=next(s for s in result['punchlist_shots'] if s['issue_id']=='issue-0')
        previous=next(i for i in result['comparisons'] if i['issue_id']=='issue-0')['previous_shot']
        self.assertEqual(current['original_flagged_reason'],'Observation 0')
        self.assertEqual(current['flagged_reason'],'Updated observation')
        self.assertEqual(previous['flagged_reason'],'Observation 0')
        displayed=next(s for s in result['shots'] if s['shot_id']=='photo-0-visit1')
        self.assertEqual(displayed['original_flagged_reason'],'Observation 0')

    def test_full_documentation_follow_up_adds_and_retakes_without_resetting_baseline(self):
        original = {
            'shotID': 'property-original', 'sessionID': 'session-full',
            'createdAt': '2026-10-01T10:30:00Z', 'building': 'B1',
            'elevation': 'North', 'detailType': 'Overview', 'angleIndex': 1,
            'shotKey': 'b1|north|overview|1', 'isGuided': True,
            'isFlagged': False, 'originalFilename': 'original.jpg',
            'storagePath': 'sessions/session-full/shots/property-original/original.jpg',
        }
        self.baseline['metadata']['shots'].append(original)
        retake = {**original, 'shotID': 'property-retake',
                  'sessionID': 'session-follow', 'createdAt': '2026-10-02T10:30:00Z',
                  'captureKind': 'retake', 'originalFilename': 'retake.jpg',
                  'storagePath': 'sessions/session-follow/shots/property-retake/retake.jpg'}
        added = {**original, 'shotID': 'property-added',
                 'sessionID': 'session-follow', 'createdAt': '2026-10-02T10:40:00Z',
                 'angleIndex': 2, 'shotKey': 'b1|north|overview|2',
                 'captureKind': 'captured', 'originalFilename': 'added.jpg',
                 'storagePath': 'sessions/session-follow/shots/property-added/added.jpg'}
        follow = source('follow', 2, 'full_documentation', [retake, added])
        follow['metadata']['fullDocumentationMode'] = 'follow_up'
        result = report_input.compose_punchlist_history([self.baseline, follow], Storage())
        entry_ids = {entry['shot_id'] for entry in result['entries']}
        self.assertEqual(result['baseline']['session_id'], 'session-full')
        self.assertIn('property-retake', entry_ids)
        self.assertIn('property-added', entry_ids)
        self.assertNotIn('property-original', entry_ids)
        self.assertEqual(len(entry_ids), 10)
        self.assertEqual(len(result['punchlist_shots']), 8)
        by_id = {shot['shot_id']: shot for shot in result['shots']}
        self.assertTrue(by_id['property-retake']['recent_update'])
        self.assertTrue(by_id['property-added']['recent_update'])
        self.assertFalse(by_id['property-original']['recent_update'])
        validation = {
            'session_id': 'session-follow', 'session_type': 'full_documentation',
            'inputs': {
                'session': {'session_id': 'session-follow', 'property_address': 'Test property',
                            'full_documentation_mode': 'follow_up'},
                'ordered_shots': result['shots'],
                'property_report_entries': result['entries'],
            },
            'guided_placeholders': result['guided'],
        }
        plan = report_renderer.build_property_plan(
            validation, report_renderer.media_lookup({}), '10/02/2026', {}, {})
        markers = {
            slot['entry']['shot_id']: slot['entry'].get('recent_update')
            for page in plan['pages'] for slot in page.get('slots', [])
        }
        self.assertTrue(markers['property-retake'])
        self.assertTrue(markers['property-added'])
        self.assertFalse(markers['photo-0-full'])

    def test_legacy_fast_lane_follow_up_without_mode_uses_prior_property_and_flags(self):
        original = {
            'shotID': 'guided-original', 'sessionID': 'session-full',
            'createdAt': '2026-10-01T10:30:00Z', 'building': 'B1',
            'elevation': 'North', 'detailType': 'Overview', 'angleIndex': 9,
            'shotKey': 'b1|north|overview|9', 'isGuided': True,
            'isFlagged': False, 'originalFilename': 'original.jpg',
            'storagePath': 'sessions/session-full/shots/guided-original/original.jpg',
        }
        self.baseline['metadata']['shots'].append(original)
        self.baseline['payload']['rawSessionJSON'] = json.dumps(self.baseline['metadata'])
        updated = {**original, 'shotID': 'guided-updated',
                   'sessionID': 'session-follow', 'createdAt': '2026-10-02T10:30:00Z',
                   'captureKind': 'retake', 'originalFilename': 'updated.jpg',
                   'storagePath': 'sessions/session-follow/shots/guided-updated/updated.jpg'}
        added = {**original, 'shotID': 'photo-added', 'sessionID': 'session-follow',
                 'createdAt': '2026-10-02T10:40:00Z', 'angleIndex': 10,
                 'shotKey': 'b1|north|overview|10', 'isGuided': False,
                 'captureKind': 'captured', 'originalFilename': 'added.jpg',
                 'storagePath': 'sessions/session-follow/shots/photo-added/added.jpg'}
        follow = source('follow', 2, 'full_documentation', [updated, added])
        follow['metadata']['appVersion'] = 'fast-lane-report-handoff-edge'
        self.assertEqual(report_input.full_documentation_mode(follow['metadata']), 'follow_up')
        result = report_input.compose_punchlist_history([self.baseline, follow], Storage())
        entry_ids = {entry['shot_id'] for entry in result['entries'] if entry['kind'] == 'photo'}
        self.assertIn('guided-updated', entry_ids)
        self.assertIn('photo-added', entry_ids)
        self.assertNotIn('guided-original', entry_ids)
        self.assertEqual(len(result['punchlist_shots']), 8)
        self.assertEqual(len(entry_ids), 10)
        follow['payload']['rawSessionJSON'] = json.dumps(follow['metadata'])
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / 'row.json').write_text(json.dumps(follow['row']))
            (root / 'payload.json').write_text(json.dumps(follow['payload']))
            (root / 'history.json').write_text(json.dumps([
                {'row': item['row'], 'payload': item['payload']}
                for item in (self.baseline, follow)
            ]))
            (root / 'storage.json').write_text(json.dumps({'objects': [
                {'bucket': 'scoutcapture-originals', 'path': photo['storagePath']}
                for item in (self.baseline, follow) for photo in item['metadata']['shots']
            ]}))
            args = SimpleNamespace(snapshot_row_fixture=str(root / 'row.json'),
                snapshot_payload_fixture=str(root / 'payload.json'),
                history_fixture=str(root / 'history.json'), storage_fixture=str(root / 'storage.json'),
                canonical_fixture=None, include_runtime=False, session_id=None, snapshot_id=None)
            validation = report_input.build_validation(args)
        self.assertEqual(validation['inputs']['session']['full_documentation_mode'], 'follow_up')
        self.assertEqual(validation['reports']['property_report']['photo_entry_count'], 10)
        self.assertEqual(validation['reports']['priority_report']['flagged_shot_count'], 8)
        self.assertEqual(validation['reports']['flagged_comparison']['current_flagged_or_resolved_count'], 8)

    def test_punchlist_update_marks_only_new_photo(self):
        result = report_input.compose_punchlist_history([self.baseline, self.visit1], Storage())
        by_id = {shot['shot_id']: shot for shot in result['shots']}
        self.assertTrue(by_id['photo-0-visit1']['recent_update'])
        self.assertFalse(by_id['photo-1-full']['recent_update'])

    def test_multiple_full_documentation_follow_ups_keep_prior_additions(self):
        def added_photo(name, day, angle):
            return {
                'shotID': f'property-{name}', 'sessionID': f'session-{name}',
                'createdAt': f'2026-10-{day:02d}T10:30:00Z', 'building': 'B1',
                'elevation': 'North', 'detailType': 'Overview', 'angleIndex': angle,
                'isGuided': True, 'isFlagged': False, 'originalFilename': f'{name}.jpg',
                'storagePath': f'sessions/session-{name}/shots/property-{name}/{name}.jpg',
            }
        first = source('first', 2, 'full_documentation', [added_photo('first', 2, 9)])
        second = source('second', 3, 'full_documentation', [added_photo('second', 3, 10)])
        for item in (first, second):
            item['metadata']['fullDocumentationMode'] = 'follow_up'
        result = report_input.compose_punchlist_history([self.baseline, first, second], Storage())
        self.assertEqual(len(result['entries']), 10)
        by_id = {shot['shot_id']: shot for shot in result['shots']}
        self.assertFalse(by_id['property-first']['recent_update'])
        self.assertTrue(by_id['property-second']['recent_update'])

    def test_later_guided_and_flagged_updates_replace_earlier_follow_up_photos(self):
        def guided_photo(name, day, capture_kind):
            return {
                'shotID': f'guided-{name}', 'sessionID': f'session-{name}',
                'createdAt': f'2026-10-{day:02d}T10:30:00Z',
                'building': 'B1', 'elevation': 'North', 'detailType': 'Overview',
                'angleIndex': 9, 'shotKey': 'b1|north|overview|9',
                'isGuided': True, 'isFlagged': False, 'captureKind': capture_kind,
                'originalFilename': f'guided-{name}.jpg',
                'storagePath': f'sessions/session-{name}/shots/guided-{name}/guided-{name}.jpg',
            }

        first_flagged = shot(9, 'first', 2)
        first_flagged['angleIndex'] = 10
        second_flagged = shot(9, 'second', 3, kind='follow_up_capture')
        second_flagged['angleIndex'] = 10
        first = source('first', 2, 'full_documentation',
                       [guided_photo('first', 2, 'captured'), first_flagged], [issue(9)])
        second = source('second', 3, 'full_documentation',
                        [guided_photo('second', 3, 'retake'), second_flagged], [issue(9)])
        for visit in (first, second):
            visit['metadata']['fullDocumentationMode'] = 'follow_up'

        result = report_input.compose_punchlist_history([self.baseline, first, second], Storage())
        entry_ids = [entry['shot_id'] for entry in result['entries'] if entry['kind'] == 'photo']
        self.assertEqual(len(entry_ids), 10)
        self.assertIn('guided-second', entry_ids)
        self.assertIn('photo-9-second', entry_ids)
        self.assertNotIn('guided-first', entry_ids)
        self.assertNotIn('photo-9-first', entry_ids)
        self.assertEqual(next(item['previous_shot_id'] for item in result['comparisons']
                              if item['issue_id'] == 'issue-9'), 'photo-9-first')

        third = source('third', 4, 'punchlist_visit',
                       [shot(9, 'third', 4, kind='follow_up_capture')], [issue(9)])
        result = report_input.compose_punchlist_history([self.baseline, first, second, third], Storage())
        entry_ids = [entry['shot_id'] for entry in result['entries'] if entry['kind'] == 'photo']
        self.assertEqual(len(entry_ids), 10)
        self.assertIn('guided-second', entry_ids)
        self.assertIn('photo-9-third', entry_ids)
        self.assertNotIn('guided-first', entry_ids)
        self.assertNotIn('photo-9-first', entry_ids)
        self.assertNotIn('photo-9-second', entry_ids)

    def test_android_guided_capture_replaces_reclassified_source_without_extra_report_photo(self):
        def guided_photo(name, angle, detail='Overview'):
            return {
                'shotID': f'guided-{name}', 'sessionID': f'session-{name}',
                'createdAt': '2026-10-01T10:30:00Z' if name == 'first' else '2026-10-02T10:30:00Z',
                'building': 'B1', 'elevation': 'North', 'detailType': detail,
                'angleIndex': angle, 'isGuided': True, 'isFlagged': False,
                'captureKind': 'captured',
                'storagePath': f'sessions/session-{name}/shots/guided-{name}/photo.jpg',
            }

        baseline_shots = [guided_photo('first', 1)] + [
            {**guided_photo(f'other-{i}', i), 'sessionID': 'session-first'} for i in range(2, 5)
        ]
        baseline = source('first', 1, 'full_documentation', baseline_shots)
        replacement = guided_photo('second', 1, 'Entry / Porch')
        replacement['supersedesShotID'] = 'guided-first'
        follow = source('second', 2, 'full_documentation', [replacement])
        follow['metadata']['fullDocumentationMode'] = 'follow_up'

        result = report_input.compose_punchlist_history([baseline, follow], Storage())
        entry_ids = [entry['shot_id'] for entry in result['entries'] if entry['kind'] == 'photo']
        self.assertEqual(len(entry_ids), 4)
        self.assertIn('guided-second', entry_ids)
        self.assertNotIn('guided-first', entry_ids)

        # The already-sealed Android export used the same slot key but marked
        # its replacement "captured" instead of "retake" and had no lineage ID.
        replacement.pop('supersedesShotID')
        replacement['detailType'] = 'Overview'
        result = report_input.compose_punchlist_history([baseline, follow], Storage())
        entry_ids = [entry['shot_id'] for entry in result['entries'] if entry['kind'] == 'photo']
        self.assertEqual(len(entry_ids), 4)
        self.assertNotIn('guided-first', entry_ids)

    def test_reclassified_guided_slot_replacement_omits_old_label_from_report(self):
        def guided_photo(name, detail, angle, day):
            return {
                'shotID': name, 'sessionID': f'session-{day}',
                'createdAt': f'2026-10-{day:02d}T10:30:00Z',
                'building': 'B1', 'elevation': 'North',
                'detailType': detail, 'angleIndex': angle,
                'isGuided': True, 'isFlagged': False, 'captureKind': 'captured',
                'storagePath': f'sessions/session-{day}/shots/{name}/photo.jpg',
            }

        original = guided_photo('entry-a2', 'Entry / Porch', 2, 1)
        baseline = source('1', 1, 'full_documentation', [
            guided_photo('entry-a1', 'Entry / Porch', 1, 1),
            original,
            guided_photo('roofline', 'Roofline', 1, 1),
            guided_photo('driveway', 'Driveway / Garage', 1, 1),
        ])
        overview = guided_photo('new-overview', 'Overview', 1, 2)
        overview['logicalShotIdentity'] = (
            'session-2|flagged|no-issue|b1|north|entry / porch|2'
        )
        follow = source('2', 2, 'full_documentation', [overview])
        follow['metadata']['fullDocumentationMode'] = 'follow_up'

        result = report_input.compose_punchlist_history([baseline, follow], Storage())
        entry_ids = [entry['shot_id'] for entry in result['entries'] if entry['kind'] == 'photo']
        self.assertEqual(len(entry_ids), 4)
        self.assertIn('new-overview', entry_ids)
        self.assertNotIn('entry-a2', entry_ids)

        restored = guided_photo('entry-restored', 'Entry / Porch', 2, 3)
        restored['logicalShotIdentity'] = (
            'session-3|flagged|no-issue|b1|north|entry / porch|2'
        )
        later = source('3', 3, 'full_documentation', [restored])
        later['metadata']['fullDocumentationMode'] = 'follow_up'
        result = report_input.compose_punchlist_history([baseline, follow, later], Storage())
        entry_ids = [entry['shot_id'] for entry in result['entries'] if entry['kind'] == 'photo']
        self.assertEqual(len(entry_ids), 4)
        self.assertIn('entry-restored', entry_ids)
        self.assertNotIn('new-overview', entry_ids)
        self.assertNotIn('entry-a2', entry_ids)

    def test_live_guided_classification_removes_obsolete_historical_slot(self):
        def guided(name, session, detail, angle, captured):
            return {
                'shotID': name, 'sessionID': session, 'createdAt': captured,
                'building': 'B1', 'elevation': 'North', 'detailType': detail,
                'angleIndex': angle, 'isGuided': True, 'isFlagged': False,
                'captureKind': 'captured',
                'storagePath': f'sessions/{session}/shots/{name}/photo.jpg',
            }

        baseline = source('first', 1, 'full_documentation', [
            guided('entry-a1', 'session-first', 'Entry / Porch', 1, '2026-10-01T10:00:00Z'),
            guided('entry-a2', 'session-first', 'Entry / Porch', 2, '2026-10-01T10:01:00Z'),
            guided('roofline', 'session-first', 'Roofline', 1, '2026-10-01T10:02:00Z'),
            guided('driveway', 'session-first', 'Driveway / Garage', 1, '2026-10-01T10:03:00Z'),
        ])
        replacement = source('second', 2, 'full_documentation', [
            guided('overview-a1', 'session-second', 'Overview', 1, '2026-10-02T10:00:00Z')
        ])
        replacement['metadata']['fullDocumentationMode'] = 'follow_up'
        result = report_input.compose_punchlist_history([baseline, replacement], Storage())
        self.assertEqual(len(result['entries']), 5)

        # A prior visit reclassified Entry / Porch A2 to Overview A1 without
        # capturing it, and a later visit replaced it. The sealed baseline
        # still has its old label, while the operational photo has moved.
        report_input.apply_operational_guided_shots(result, {
            'entry-a2': {'building': 'B1', 'elevation': 'North',
                         'detail_type': 'Overview', 'angle_index': 1,
                         'lifecycle_state': 'active'},
            'overview-a1': {'building': 'B1', 'elevation': 'North',
                            'detail_type': 'Overview', 'angle_index': 1,
                            'lifecycle_state': 'active'},
        })
        ids = [entry['shot_id'] for entry in result['entries']]
        self.assertEqual(len(ids), 4)
        self.assertIn('overview-a1', ids)
        self.assertNotIn('entry-a2', ids)

        no_replacement = report_input.compose_punchlist_history([baseline], Storage())
        report_input.apply_operational_guided_shots(no_replacement, {
            'entry-a2': {'building': 'B1', 'elevation': 'North',
                         'detail_type': 'Overview', 'angle_index': 1,
                         'lifecycle_state': 'active'},
        })
        self.assertEqual(len(no_replacement['entries']), 4)
        self.assertEqual(next(shot for shot in no_replacement['shots']
                              if shot['shot_id'] == 'entry-a2')['detail_type'], 'Overview')

    def test_one_of_eight_replaces_only_updated_property_photo(self):
        result = report_input.compose_punchlist_history([self.baseline, self.visit1], Storage())
        self.assertEqual(len(result['punchlist_shots']), 8)
        self.assertEqual({s['shot_id'] for s in result['punchlist_shots']},
                         {'photo-0-visit1'} | {f'photo-{i}-full' for i in range(1, 8)})
        self.assertEqual(len(result['entries']), 8)
        self.assertEqual({e['shot_id'] for e in result['entries']},
                         {'photo-0-visit1'} | {f'photo-{i}-full' for i in range(1, 8)})
        self.assertNotIn('photo-0-full', [e['shot_id'] for e in result['entries']])
        self.assertEqual(result['baseline']['session_id'], 'session-full')
        self.assertEqual(result['comparisons'][0]['matching_rule'], 'same_issue_id')
        self.assertEqual(next(item['previous_shot_id'] for item in result['comparisons']
                              if item['issue_id'] == 'issue-0'), 'photo-0-full')

    def test_property_shows_only_latest_photo_and_uses_current_visit_time(self):
        self.visit1['metadata']['shots'][0]['createdAt'] = '2026-10-02T10:45:00Z'
        result = report_input.compose_punchlist_history([self.baseline, self.visit1], Storage())
        validation = {
            'session_id': 'session-visit1', 'session_type': 'punchlist_visit',
            'inputs': {'session': {'session_id': 'session-visit1',
                                   'started_at_utc': '2026-10-02T10:00:00Z',
                                   'ended_at_utc': '2026-10-02T11:00:00Z'},
                       'ordered_shots': result['shots'],
                       'punchlist_shots': result['punchlist_shots'],
                       'property_report_entries': result['entries']},
        }
        entries = report_renderer.property_entries(validation, report_renderer.media_lookup({}))
        self.assertEqual(len(entries), 8)
        self.assertEqual(sum(e['shot_id'] == 'photo-0-visit1' for e in entries), 1)
        self.assertNotIn('photo-0-full', [e['shot_id'] for e in entries])
        self.assertFalse(any('FOLLOW-UP PHOTO' in e['caption'] for e in entries))
        self.assertEqual(next(e['captured_at_utc'] for e in entries if e['shot_id'] == 'photo-0-visit1'),
                         '2026-10-02T10:45:00Z')
        self.assertEqual(next(e['captured_at_utc'] for e in entries if e['shot_id'] == 'photo-1-full'),
                         '2026-10-01T10:30:00Z')
        self.assertEqual(report_renderer.time_window(validation), '6:45 AM')
        priority = report_renderer.build_priority_plan(
            validation, report_renderer.media_lookup({}), '10/02/2026', {}, {})
        priority_shot_ids = [slot['entry']['shot_id'] for page in priority['pages']
                             for slot in page.get('slots', [])]
        self.assertIn('photo-0-visit1', priority_shot_ids)
        self.assertNotIn('photo-0-full', priority_shot_ids)
        self.assertEqual(len(priority_shot_ids), 8)

    def test_status_only_visit_time_does_not_claim_old_photo_time(self):
        result = report_input.compose_punchlist_history([self.baseline], Storage())
        validation = {
            'session_id': 'session-status', 'session_type': 'punchlist_visit',
            'inputs': {'session': {'session_id': 'session-status',
                                   'started_at_utc': '2026-10-02T10:00:00Z',
                                   'ended_at_utc': '2026-10-02T11:00:00Z'},
                       'ordered_shots': result['shots']},
        }
        self.assertEqual(report_renderer.time_window(validation), '6:00 AM to 7:00 AM')

    def test_full_report_cover_time_excludes_carried_pending_review_photo(self):
        validation = {
            'session_id': 'session-current', 'session_type': 'full_documentation',
            'inputs': {
                'session': {'session_id': 'session-current',
                            'started_at_utc': '2026-11-25T20:30:00Z',
                            'ended_at_utc': '2026-11-25T20:40:00Z'},
                'ordered_shots': [
                    {'session_id': 'session-prior', 'source_shot_session_id': 'session-prior',
                     'captured_at_utc': '2026-11-25T04:06:00Z', 'issue_status': 'pending_review'},
                    {'session_id': 'session-current', 'source_shot_session_id': 'session-current',
                     'captured_at_utc': '2026-11-25T20:35:00Z'},
                    {'session_id': 'session-current', 'source_shot_session_id': 'session-current',
                     'captured_at_utc': '2026-11-25T20:36:00Z'},
                ],
            },
        }
        self.assertEqual(report_renderer.time_window(validation), '3:35 PM to 3:36 PM')

    def test_multiple_visits_and_resolved_state(self):
        self.visit2['metadata']['issues'].append(issue(0, 'resolved'))
        self.visit2['payload']['rawSessionJSON'] = json.dumps(self.visit2['metadata'])
        result = report_input.compose_punchlist_history(
            [self.baseline, self.visit1, self.visit2], Storage())
        self.assertEqual(len(result['punchlist_shots']), 8)
        by_issue = {s['issue_id']: s for s in result['punchlist_shots']}
        self.assertEqual(by_issue['issue-0']['shot_id'], 'photo-0-visit1')
        self.assertTrue(by_issue['issue-0']['is_resolved_in_session'])
        self.assertEqual(by_issue['issue-0']['captured_at_utc'], '2026-10-02T10:30:00Z')
        self.assertEqual(by_issue['issue-1']['shot_id'], 'photo-1-visit2')
        self.assertEqual(by_issue['issue-2']['shot_id'], 'photo-2-full')
        self.assertEqual(by_issue['issue-2']['captured_at_utc'], '2026-10-01T10:30:00Z')

    def test_many_selective_visits_keep_the_original_baseline(self):
        visits = [source(f'visit-{i}', i + 2, 'punchlist_visit',
                         [shot(i, f'visit-{i}', i + 2, kind='follow_up_capture')],
                         [issue(i)]) for i in range(7)]
        result = report_input.compose_punchlist_history([self.baseline, *visits], Storage())
        self.assertEqual(len(result['punchlist_shots']), 8)
        self.assertEqual(result['baseline']['snapshot_id'], 'snapshot-full')
        self.assertEqual(result['punchlist_shots'][-1]['shot_id'], 'photo-6-visit-6')
        self.assertEqual(len(result['entries']), 8)
        self.assertEqual({e['shot_id'] for e in result['entries']},
                         {f'photo-{i}-visit-{i}' for i in range(7)} | {'photo-7-full'})

    def test_untyped_follow_up_is_not_a_full_baseline(self):
        metadata = dict(self.visit1['metadata'])
        metadata.pop('sessionType')
        self.assertEqual(report_input.normalized_session_type(metadata), 'punchlist_visit')

    def test_new_full_session_replaces_guided_baseline(self):
        full2 = source('full2', 4, 'full_documentation', [shot(0, 'full2', 4, guided=True)],
                       [issue(0)], [{'id': 'new-guided'}])
        visit3 = source('visit3', 5, 'punchlist_visit', [shot(0, 'visit3', 5)], [issue(0)])
        result = report_input.compose_punchlist_history(
            [self.baseline, self.visit1, full2, visit3], Storage())
        self.assertEqual(result['baseline']['session_id'], 'session-full2')
        self.assertEqual([e['shot_id'] for e in result['entries']],
                         ['photo-0-visit3'])

    def test_repeated_updates_replace_by_issue_identity(self):
        # Two different issues share a location; only the updated issue is replaced.
        self.baseline['metadata']['shots'][1]['angleIndex'] = 1
        self.baseline['metadata']['shots'][0]['angleIndex'] = 1
        repeat = source('repeat', 4, 'punchlist_visit',
                        [shot(0, 'repeat', 4, kind='follow_up_capture')], [issue(0)])
        result = report_input.compose_punchlist_history(
            [self.baseline, self.visit1, repeat], Storage())
        ids = [e['shot_id'] for e in result['entries']]
        self.assertEqual(len(ids), 8)
        self.assertIn('photo-0-repeat', ids)
        self.assertIn('photo-1-full', ids)
        self.assertNotIn('photo-0-full', ids)
        self.assertNotIn('photo-0-visit1', ids)
        previous = next(item for item in result['comparisons'] if item['issue_id'] == 'issue-0')
        self.assertEqual(previous['previous_shot_id'], 'photo-0-visit1')

    def test_guided_promotion_replaces_reclassified_retake_through_punchlist(self):
        # QA 10.30: an Overview retake was relabeled Pool before it was flagged.
        original = dict(shot(1, 'full', 1, guided=True), issueID=None, isFlagged=False)
        other = dict(shot(2, 'full', 1, guided=True), issueID=None, isFlagged=False)
        retake = dict(shot(1, 'retake', 2, guided=True, kind='retake'), issueID=None,
                      isFlagged=False, supersedesShotID=original['shotID'])
        flag = dict(shot(1, 'flag', 3, guided=True), detailType='Pool / Outdoor Amenities',
                    supersedesShotID=retake['shotID'],
                    logicalShotIdentity='session-flag|flagged|issue-1|b1|north|overview|1')
        full = source('full', 1, 'full_documentation', [original, other])
        follow = source('retake', 2, 'full_documentation', [retake])
        promotion = source('flag', 3, 'full_documentation', [flag], [issue(1)])
        for visit in (follow, promotion):
            visit['metadata']['fullDocumentationMode'] = 'follow_up'
        visits = [full, follow, promotion]
        live = {retake['shotID']: {'detail_type': flag['detailType'], 'angle_index': 1}}
        result = report_input.compose_punchlist_history(visits, Storage())
        report_input.apply_operational_guided_shots(result, live)
        self.assertEqual([e['shot_id'] for e in result['entries']], [flag['shotID'], other['shotID']])
        self.assertEqual(result['punchlist_shots'][0]['angle_index'], 1)
        self.assertIn(retake['shotID'], {s['shot_id'] for s in result['shots']})
        for status in ('pending_review', 'resolved'):
            update = dict(shot(1, 'update', 4, status=status, kind='resolved_capture'),
                          detailType=flag['detailType'])
            punch = source('update', 4, 'punchlist_visit', [update], [issue(1, status)])
            result = report_input.compose_punchlist_history(visits + [punch], Storage())
            self.assertEqual([e['shot_id'] for e in result['entries']], [update['shotID'], other['shotID']])
            self.assertEqual(result['comparisons'][0]['previous_shot_id'], flag['shotID'])
        old = report_input.compose_punchlist_history([full, follow], Storage())
        self.assertEqual(old['entries'][0]['shot_id'], retake['shotID'])

    def test_promoted_follow_up_addition_keeps_independent_issue_and_newer_guided_photo(self):
        full = source('full', 1, 'full_documentation', [dict(shot(2, 'full', 1, True),
                                                           issueID=None, isFlagged=False)])
        regular = dict(shot(1, 'added', 2, True), issueID=None, isFlagged=False)
        flag = dict(shot(1, 'flag', 3, True), supersedesShotID=regular['shotID'])
        separate = dict(shot(8, 'flag', 3), angleIndex=1)
        new = dict(shot(1, 'fresh', 4, True), issueID=None, isFlagged=False)
        visits = [source('added', 2, 'full_documentation', [regular]),
                  source('flag', 3, 'full_documentation', [flag, separate], [issue(1), issue(8)]),
                  source('fresh', 4, 'full_documentation', [new])]
        for visit in visits:
            visit['metadata']['fullDocumentationMode'] = 'follow_up'
        for count in (2, 3):
            result = report_input.compose_punchlist_history([full] + visits[:count], Storage())
            ids = [entry['shot_id'] for entry in result['entries']]
            self.assertCountEqual(ids, ['photo-2-full', flag['shotID'], separate['shotID']]
                                  + ([new['shotID']] if count == 3 else []))

    def test_guided_promotion_without_predecessor_requires_unambiguous_guided_match(self):
        regular = dict(shot(1, 'full', 1, True), issueID=None, isFlagged=False)
        full = source('full', 1, 'full_documentation', [regular])
        flag = shot(1, 'flag', 2, True)
        follow = source('flag', 2, 'full_documentation', [flag], [issue(1)])
        follow['metadata']['fullDocumentationMode'] = 'follow_up'
        def ids():
            return [e['shot_id'] for e in report_input.compose_punchlist_history(
                [full, follow], Storage())['entries']]
        self.assertEqual(ids(), [flag['shotID']])
        flag['supersedesShotID'] = 'unrelated-id'
        self.assertCountEqual(ids(), [regular['shotID'], flag['shotID']])
        flag.pop('supersedesShotID')
        flag['isGuided'] = False
        self.assertCountEqual(ids(), [regular['shotID'], flag['shotID']])
        flag['isGuided'] = True
        full['metadata']['shots'].append(dict(regular, shotID='ambiguous'))
        self.assertCountEqual(ids(), [regular['shotID'], 'ambiguous', flag['shotID']])

    def test_guided_promotion_preserves_nonconsecutive_angle_in_property_index_and_photo(self):
        regular = dict(shot(7, 'full', 1, True), issueID=None, isFlagged=False)
        flag = dict(shot(7, 'follow', 2, True), supersedesShotID=regular['shotID'])
        full = source('full', 1, 'full_documentation', [regular])
        follow = source('follow', 2, 'full_documentation', [flag], [issue(7)])
        follow['metadata']['fullDocumentationMode'] = 'follow_up'
        result = report_input.compose_punchlist_history([full, follow], Storage())
        validation = {'inputs': {'ordered_shots': result['shots'],
                                 'property_report_entries': result['entries']}}
        entries = report_renderer.property_entries(validation, report_renderer.MediaLookup({}, [], []))
        self.assertEqual([(s['shot_id'], s['angle_index'], s['visual_state']) for s in entries],
                         [(flag['shotID'], 7, 'flagged')])
        self.assertTrue(entries[0]['caption'].endswith('ANGLE 7'))

    def test_new_issue_is_added_without_replacing_an_unrelated_guided_photo(self):
        new_issue = source('new', 4, 'punchlist_visit',
                           [shot(8, 'new', 4, kind='follow_up_capture')], [issue(8)])
        result = report_input.compose_punchlist_history([self.baseline, new_issue], Storage())
        self.assertEqual(len(result['entries']), 9)
        self.assertEqual({e['shot_id'] for e in result['entries']},
                         {f'photo-{i}-full' for i in range(8)} | {'photo-8-new'})

    def test_no_full_baseline_and_reference_does_not_replace_photo(self):
        reference = source('reference', 4, 'punchlist_visit',
                           [shot(0, 'reference', 4, kind='reference')], [issue(0)])
        result = report_input.compose_punchlist_history([self.visit1, reference], Storage())
        self.assertIsNone(result['baseline'])
        self.assertEqual(result['entries'], [])
        self.assertEqual(result['punchlist_shots'][0]['shot_id'], 'photo-0-visit1')

    def test_validation_composes_a_complete_package(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / 'row.json').write_text(json.dumps(self.visit2['row']))
            (root / 'payload.json').write_text(json.dumps(self.visit2['payload']))
            (root / 'history.json').write_text(json.dumps([
                {'row': source['row'], 'payload': source['payload']}
                for source in (self.baseline, self.visit1, self.visit2)]))
            objects = [{'bucket': 'scoutcapture-originals', 'path': shot['storagePath']}
                       for source in (self.baseline, self.visit1, self.visit2)
                       for shot in source['metadata']['shots']]
            (root / 'storage.json').write_text(json.dumps({'objects': objects}))
            args = SimpleNamespace(snapshot_row_fixture=str(root / 'row.json'),
                snapshot_payload_fixture=str(root / 'payload.json'),
                history_fixture=str(root / 'history.json'),
                storage_fixture=str(root / 'storage.json'), canonical_fixture=None,
                include_runtime=False, session_id=None, snapshot_id=None)
            validation = report_input.build_validation(args)
        self.assertTrue(validation['renderable_remotely'])
        self.assertTrue(validation['reports']['property_report']['applicable'])
        self.assertEqual(validation['reports']['priority_report']['flagged_shot_count'], 8)
        self.assertEqual(validation['reports']['flagged_comparison']['comparison_count'], 8)
        self.assertEqual(validation['source_provenance']['guided_baseline']['snapshot_id'], 'snapshot-full')
        self.assertEqual(validation['inputs']['ordered_shots'][0]['shot_id'], 'photo-0-full')

    def test_new_full_capture_keeps_pending_review_evidence_only(self):
        pending = source('pending', 2, 'punchlist_visit', [
            shot(1, 'pending', 2, status='pending_review', kind='resolved_capture'),
            shot(2, 'pending', 2, status='resolved', kind='resolved_capture'),
        ], [issue(1, 'pending_review'), issue(2, 'resolved')])
        current_photo = shot(3, 'new-full', 3, guided=True)
        current_photo.update(issueID=None, isFlagged=False)
        # A new Full Documentation snapshot includes only its new capture;
        # the older pending item is present in property history, not here.
        current = source('new-full', 3, 'full_documentation', [current_photo])
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / 'row.json').write_text(json.dumps(current['row']))
            (root / 'payload.json').write_text(json.dumps(current['payload']))
            (root / 'history.json').write_text(json.dumps([
                {'row': item['row'], 'payload': item['payload']}
                for item in (self.baseline, pending, current)
            ]))
            (root / 'storage.json').write_text(json.dumps({'objects': [
                {'bucket': 'scoutcapture-originals', 'path': photo['storagePath']}
                for item in (self.baseline, pending, current) for photo in item['metadata']['shots']
            ]}))
            args = SimpleNamespace(snapshot_row_fixture=str(root / 'row.json'),
                snapshot_payload_fixture=str(root / 'payload.json'), history_fixture=str(root / 'history.json'),
                storage_fixture=str(root / 'storage.json'), canonical_fixture=None,
                include_runtime=False, session_id=None, snapshot_id=None)
            validation = report_input.build_validation(args)
        report_ids = [entry['shot_id'] for entry in validation['inputs']['property_report_entries']
                      if entry['kind'] == 'photo']
        self.assertEqual(set(report_ids), {'photo-3-new-full', 'photo-1-pending'})
        self.assertEqual(validation['reports']['property_report']['photo_entry_count'], 2)

    def test_validation_uses_prior_property_and_flags_for_photo_only_follow_up(self):
        added = {
            'shotID': 'property-added', 'sessionID': 'session-follow',
            'createdAt': '2026-10-02T10:40:00Z', 'building': 'B1',
            'elevation': 'North', 'detailType': 'Overview', 'angleIndex': 9,
            'isGuided': True, 'isFlagged': False, 'originalFilename': 'added.jpg',
            'storagePath': 'sessions/session-follow/shots/property-added/added.jpg',
        }
        follow = source('follow', 2, 'full_documentation', [added])
        follow['metadata']['fullDocumentationMode'] = 'follow_up'
        follow['payload']['rawSessionJSON'] = json.dumps(follow['metadata'])
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / 'row.json').write_text(json.dumps(follow['row']))
            (root / 'payload.json').write_text(json.dumps(follow['payload']))
            (root / 'history.json').write_text(json.dumps([
                {'row': item['row'], 'payload': item['payload']}
                for item in (self.baseline, follow)
            ]))
            (root / 'storage.json').write_text(json.dumps({'objects': [
                {'bucket': 'scoutcapture-originals', 'path': photo['storagePath']}
                for item in (self.baseline, follow) for photo in item['metadata']['shots']
            ]}))
            args = SimpleNamespace(snapshot_row_fixture=str(root / 'row.json'),
                snapshot_payload_fixture=str(root / 'payload.json'),
                history_fixture=str(root / 'history.json'), storage_fixture=str(root / 'storage.json'),
                canonical_fixture=None, include_runtime=False, session_id=None, snapshot_id=None)
            validation = report_input.build_validation(args)
        self.assertTrue(validation['renderable_remotely'])
        self.assertEqual(validation['inputs']['session']['full_documentation_mode'], 'follow_up')
        self.assertEqual(validation['reports']['property_report']['photo_entry_count'], 9)
        self.assertEqual(validation['reports']['priority_report']['flagged_shot_count'], 8)
        self.assertTrue(next(shot['recent_update'] for shot in validation['inputs']['ordered_shots']
                             if shot['shot_id'] == 'property-added'))

    def test_legacy_validation_uses_pending_photos_from_exact_sealed_visit(self):
        earlier = source('earlier', 2, 'punchlist_visit', [
            shot(0, 'earlier', 2, status='pending_review', kind='resolved_capture')
        ])
        visit = source('legacy', 3, 'punchlist_visit', [
            shot(1, 'legacy', 3, status='pending_review', kind='resolved_capture'),
            shot(2, 'legacy', 3, status='resolved', kind='resolved_capture'),
        ])
        row = visit['row']
        raw = visit['payload']['rawSessionJSON']
        row['raw_session_json_sha256'] = hashlib.sha256(raw.encode()).hexdigest()

        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / 'row.json').write_text(json.dumps(row))
            (root / 'payload.json').write_text(json.dumps(visit['payload']))
            (root / 'history.json').write_text(json.dumps([
                {'row': item['row'], 'payload': item['payload']} for item in (self.baseline, earlier, visit)
            ]))
            (root / 'storage.json').write_text(json.dumps({'objects': [
                {'bucket': 'scoutcapture-originals', 'path': photo['storagePath']}
                for item in (self.baseline, earlier, visit) for photo in item['metadata']['shots']
            ]}))
            args = SimpleNamespace(snapshot_row_fixture=str(root / 'row.json'),
                snapshot_payload_fixture=str(root / 'payload.json'),
                history_fixture=str(root / 'history.json'), storage_fixture=str(root / 'storage.json'),
                canonical_fixture=None, include_runtime=False, session_id=None, snapshot_id=row['id'],
                legacy_review_source=True, snapshot_history_only=True)
            validation = report_input.build_validation(args)
            self.assertEqual(
                validation['source_provenance']['legacy_pending_resolution_photos'],
                [{'shot_id': 'photo-1-legacy', 'observation_id': 'issue-1'}],
            )
            (root / 'row.json').write_text(json.dumps({**row, 'raw_session_json_sha256': '0' * 64}))
            with self.assertRaisesRegex(report_input.Phase1Error, 'sealed snapshot hash'):
                report_input.build_validation(args)

    def test_validation_without_full_baseline_skips_property_report(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / 'row.json').write_text(json.dumps(self.visit2['row']))
            (root / 'payload.json').write_text(json.dumps(self.visit2['payload']))
            (root / 'history.json').write_text(json.dumps([
                {'row': source['row'], 'payload': source['payload']}
                for source in (self.visit1, self.visit2)]))
            objects = [{'bucket': 'scoutcapture-originals', 'path': shot['storagePath']}
                       for source in (self.visit1, self.visit2)
                       for shot in source['metadata']['shots']]
            (root / 'storage.json').write_text(json.dumps({'objects': objects}))
            args = SimpleNamespace(snapshot_row_fixture=str(root / 'row.json'),
                snapshot_payload_fixture=str(root / 'payload.json'),
                history_fixture=str(root / 'history.json'),
                storage_fixture=str(root / 'storage.json'), canonical_fixture=None,
                include_runtime=False, session_id=None, snapshot_id=None)
            validation = report_input.build_validation(args)
        self.assertFalse(validation['reports']['property_report']['applicable'])
        self.assertEqual(validation['inputs']['property_report_entries'], [])

    def test_portal_activity_status_and_priority(self):
        composition = report_input.compose_punchlist_history([self.baseline, self.visit1], Storage())
        report_input.apply_operational_overlays(composition, {
            'issue-0': {'activity_status': 'resolved', 'activity_priority': 'critical'}})
        by_issue = {shot['issue_id']: shot for shot in composition['punchlist_shots']}
        self.assertTrue(by_issue['issue-0']['is_resolved_in_session'])
        self.assertEqual(by_issue['issue-0']['normalized_priority'], 'critical')
        self.assertEqual(by_issue['issue-0']['captured_at_utc'], '2026-10-02T10:30:00Z')

    def test_retained_baseline_photo_uses_same_review_status_in_all_reports(self):
        prior = source('prior', 1, 'punchlist_visit', [shot(1, 'prior', 1)], [issue(1)])
        baseline = source('full', 2, 'full_documentation',
                          [shot(1, 'full', 2, guided=True, status='pending_review', kind='resolved_capture')],
                          [{**issue(1, 'pending_review'), 'currentReason': 'Updated observation'}])
        current = source('visit', 3, 'punchlist_visit',
                         [shot(12, 'visit', 3, status='pending_review', kind='resolved_capture')],
                         [issue(12, 'pending_review')])
        composition = report_input.compose_punchlist_history([prior, baseline, current], Storage())
        report_input.apply_operational_overlays(composition, {
            'issue-1': {'activity_status': 'resolved', 'activity_priority': 'low'},
            'issue-12': {'activity_status': 'resolved'},
        }, {'photo-12-visit'})
        validation = {
            'inputs': {'session': {'session_id': 'session-visit'},
                       'ordered_shots': composition['shots'],
                       'punchlist_shots': composition['punchlist_shots'],
                       'property_report_entries': composition['entries']},
            'comparisons': {'items': composition['comparisons']},
        }
        lookup = report_renderer.media_lookup({})
        for build_plan in (report_renderer.build_property_plan,
                           report_renderer.build_comparison_plan,
                           report_renderer.build_priority_plan):
            with self.subTest(report=build_plan.__name__):
                plan = build_plan(validation, lookup, '10/03/2026', {}, {})
                statuses = [line['visual_state'] for page in plan['pages']
                            for line in page.get('lines', []) if line['kind'] == 'photoItem']
                self.assertCountEqual(statuses, ['resolved', 'pending_review'])
        property_plan = report_renderer.build_property_plan(validation, lookup, '10/03/2026', {}, {})
        approved = next(slot['entry'] for page in property_plan['pages'] for slot in page.get('slots', [])
                        if slot['entry']['shot_id'] == 'photo-1-full')
        self.assertEqual(approved['normalized_priority'], 'low')
        self.assertEqual(approved['captured_at_utc'], '2026-10-02T10:30:00Z')
        self.assertEqual(approved['original_flagged_reason'], 'Observation 1')
        self.assertEqual(approved['flagged_reason'], 'Updated observation')

    def test_portal_activity_scope_cannot_mix_organizations(self):
        class Client:
            def select_rows(self, table, query):
                if table == 'observations':
                    return [{'id': 'issue-0', 'org_id': ORG, 'property_id': PROPERTY,
                             'status': 'active', 'priority': 'high'}]
                return [{'id': 'activity-other-org', 'observation_id': 'issue-0',
                         'org_id': 'org-b', 'property_id': PROPERTY,
                         'activity_type': 'status_changed', 'to_value': 'resolved'}]
        with self.assertRaises(report_input.Phase1Error):
            report_input.operational_issue_overlays(Client(), self.visit1['row'], ['issue-0'])

    def test_scope_rejects_cross_property_and_organization(self):
        class Args:
            history_fixture = None
        current = self.visit1
        for wrong in (source('other-property', 1, 'full_documentation', [],
                             property_id='property-b'),
                      source('other-org', 1, 'full_documentation', [], org_id='org-b')):
            class Client:
                def select_rows(self, *args):
                    return [wrong['row']]
                def download_storage_json(self, *args):
                    return wrong['payload']
            with self.assertRaises(report_input.Phase1Error):
                report_input.scoped_snapshot_history(Args(), Client(), current['row'],
                                                     current['payload'], current['metadata'])


if __name__ == '__main__':
    unittest.main()
