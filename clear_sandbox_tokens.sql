-- Clear all device tokens since we're switching from sandbox to production
-- Device tokens are environment-specific, so old sandbox tokens won't work with production APNs
DELETE FROM user_device_tokens; 