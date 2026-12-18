-- Activate only after the recovery functions and preservation guards are installed.
select cron.schedule('recover-expired-camera-checkouts','* * * * *',
    'select public.recover_expired_camera_checkouts()');
