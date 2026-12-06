import test, { after } from 'node:test';
import assert from 'node:assert/strict';

const originalFetch = globalThis.fetch;
const originalDeno = globalThis.Deno;
const values = { SUPABASE_SERVICE_ROLE_KEY: 'test-service', SUPABASE_URL: 'https://chlvazmtucoszicehtnm.supabase.co', GITHUB_REPORT_WORKER_TOKEN: 'test-dispatch', REPORT_PACKAGE_DISPATCH_SECRET: 'old-webhook-secret' };
let handler;
globalThis.Deno = { env: { get: (key) => values[key] }, serve: (callback) => { handler = callback; } };
await import('../../supabase/functions/report-package-dispatch/index.ts');
after(() => { globalThis.fetch = originalFetch; if (originalDeno) globalThis.Deno = originalDeno; else delete globalThis.Deno; });
const id = '11111111-1111-1111-1111-111111111111';
const request = (key, requestId = id) => new Request('https://example.test', { method: 'POST', headers: { 'content-type': 'application/json', 'x-scoutcapture-service-key': key }, body: JSON.stringify({ tenant_comparison_request_id: requestId }) });

test('tenant dispatch requires the server service key and a queued authorized request', async () => {
  let fetchCount = 0;
  globalThis.fetch = async () => { fetchCount++; return new Response('[]', { status: 200 }); };
  assert.equal((await handler(request('wrong'))).status, 401);
  assert.equal(fetchCount, 0);
  assert.equal((await handler(request('test-service', 'invalid'))).status, 400);
  assert.equal(fetchCount, 0);
  assert.equal((await handler(request('test-service'))).status, 404);
  assert.equal(fetchCount, 1);
});
test('tenant dispatch targets the existing workflow on main without triggering a session report', async () => {
  const calls = [];
  globalThis.fetch = async (url, options) => {
    calls.push({ url, options });
    return calls.length === 1 ? new Response(JSON.stringify([{ id }]), { status: 200 }) : new Response(null, { status: 204 });
  };
  assert.equal((await handler(request('test-service'))).status, 202);
  assert.match(calls[0].url, /kind=eq.tenant_comparison/);
  const body = JSON.parse(calls[1].options.body);
  assert.equal(body.ref, 'main');
  assert.equal(calls[1].options.headers['user-agent'], 'scoutcapture-report-package-dispatch');
  assert.deepEqual(body.inputs, { tenant_comparison_request_id: id, trigger_source: 'on_demand_tenant_comparison' });
});
test('Dev 2 tenant dispatch selects the Dev 2 worker credentials', async () => {
  const calls = [];
  values.SUPABASE_URL = 'https://crcylkfymmbtlmnomjwd.supabase.co';
  globalThis.fetch = async (url, options) => {
    calls.push({ url, options });
    return calls.length === 1 ? new Response(JSON.stringify([{ id }]), { status: 200 }) : new Response(null, { status: 204 });
  };
  try {
    assert.equal((await handler(request('test-service'))).status, 202);
    assert.deepEqual(JSON.parse(calls[1].options.body).inputs, {
      tenant_comparison_request_id: id,
      trigger_source: 'on_demand_tenant_comparison',
      backend_target: 'dev2',
    });
  } finally {
    values.SUPABASE_URL = 'https://chlvazmtucoszicehtnm.supabase.co';
  }
});
test('Follow Up dispatch checks its own queued kind and sends a distinct workflow input', async () => {
  const calls = [];
  globalThis.fetch = async (url, options) => {
    calls.push({ url, options });
    return calls.length === 1 ? new Response(JSON.stringify([{ id }]), { status: 200 }) : new Response(null, { status: 204 });
  };
  const followUp = new Request('https://example.test', { method: 'POST',
    headers: { 'x-scoutcapture-service-key': 'test-service' },
    body: JSON.stringify({ follow_up_property_request_id: id }) });
  assert.equal((await handler(followUp)).status, 202);
  assert.match(calls[0].url, /kind=eq.follow_up_property/);
  assert.deepEqual(JSON.parse(calls[1].options.body).inputs, {
    follow_up_property_request_id: id, trigger_source: 'on_demand_follow_up_property',
  });
});
test('the original snapshot webhook still requires its existing secret', async () => {
  const response = await handler(new Request('https://example.test', { method: 'POST', body: JSON.stringify({ type: 'INSERT', table: 'session_snapshots' }) }));
  assert.equal(response.status, 401);
});
test('Dev 2 completed snapshot dispatch includes the Dev 2 worker target', async () => {
  const calls = [];
  values.SUPABASE_URL = 'https://crcylkfymmbtlmnomjwd.supabase.co';
  globalThis.fetch = async (url, options) => {
    calls.push({ url, options });
    return new Response(null, { status: 204 });
  };
  const payload = {
    type: 'INSERT', schema: 'public', table: 'session_snapshots',
    record: { id, session_id: id, org_id: id, property_id: id,
      snapshot_kind: 'completed', session_status: 'completed', is_sealed: true, deleted_at: null },
  };
  try {
    const response = await handler(new Request('https://example.test', {
      method: 'POST', headers: { 'x-scoutcapture-report-trigger-secret': 'old-webhook-secret' },
      body: JSON.stringify(payload),
    }));
    assert.equal(response.status, 202);
    assert.deepEqual(JSON.parse(calls[0].options.body).inputs, {
      session_id: id, snapshot_id: id, backend_target: 'dev2',
      trigger_source: 'supabase_session_snapshot_insert',
    });
  } finally {
    values.SUPABASE_URL = 'https://chlvazmtucoszicehtnm.supabase.co';
  }
});

test('registered current secret keys work when legacy keys are disabled, and other keys fail closed', async () => {
  values.SUPABASE_SECRET_KEYS = JSON.stringify({ default: 'sb_secret_current', rotated: 'sb_secret_rotated' });
  let calls = 0;
  globalThis.fetch = async (_url, options) => {
    calls++;
    if (calls % 2 === 1) {
      assert.equal(options.headers.apikey, 'sb_secret_rotated');
      return new Response(JSON.stringify([{ id }]), { status: 200 });
    }
    return new Response(null, { status: 204 });
  };
  try {
    assert.equal((await handler(request('test-service'))).status, 401);
    assert.equal((await handler(request('sb_secret_other_project'))).status, 401);
    assert.equal((await handler(request('sb_publishable_public'))).status, 401);
    assert.equal(calls, 0);
    assert.equal((await handler(request('sb_secret_rotated'))).status, 202);
    values.SUPABASE_SECRET_KEYS = '{bad json';
    assert.equal((await handler(request('test-service'))).status, 401);
  } finally { delete values.SUPABASE_SECRET_KEYS; }
});

test('reviewed dispatch requires a service key and sends only the queued request id', async () => {
  const calls = [];
  const reviewedRequest = (key, payload = { reviewed_report_request_id: id }) => new Request('https://example.test', {
    method: 'POST', headers: { 'x-scoutcapture-service-key': key }, body: JSON.stringify(payload),
  });
  globalThis.fetch = async (url, options) => {
    calls.push({ url, options });
    return calls.length === 1 ? new Response(JSON.stringify([{ id }])) : new Response(null, { status: 204 });
  };
  assert.equal((await handler(reviewedRequest('wrong'))).status, 401);
  assert.equal((await handler(reviewedRequest('test-service', {
    reviewed_report_request_id: id, tenant_comparison_request_id: id,
  }))).status, 400);
  assert.equal(calls.length, 0);

  const response = await handler(reviewedRequest('test-service'));
  assert.equal(response.status, 202);
  assert.deepEqual(await response.json(), { ok: true, dispatched: true });
  assert.match(calls[0].url, /reviewed_report_requests\?id=eq\.[^&]+&status=eq\.queued/);
  assert.deepEqual(JSON.parse(calls[1].options.body).inputs, {
    reviewed_report_request_id: id, trigger_source: 'on_demand_reviewed_report',
  });
});
