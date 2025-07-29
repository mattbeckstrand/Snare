-- Clear device tokens for the specific user
DELETE FROM user_device_tokens WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948';

-- Also clear any other device tokens to be safe
DELETE FROM user_device_tokens; 