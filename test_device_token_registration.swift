import Foundation

// Simple test to verify device token registration
print("🔍 Testing Device Token Registration")

// Check if device tokens exist in database
let testQuery = """
SELECT 
    COUNT(*) as token_count,
    COUNT(DISTINCT user_id) as user_count
FROM user_device_tokens;
"""

print("📱 Run this query in Supabase SQL Editor:")
print(testQuery)
print("")
print("Expected results:")
print("- token_count: Should be > 0 if tokens are registered")
print("- user_count: Should be > 0 if users have tokens")
print("")
print("If both are 0, then device token registration is failing.")
print("Check your app logs for:")
print("✅ [AppDelegate] Device Token received: [token]")
print("✅ Device token successfully sent to backend: [token]") 