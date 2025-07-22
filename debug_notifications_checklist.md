# Push Notification Debugging Checklist

## 🔍 **Step-by-Step Debugging**

### **1. iOS System Settings**
Go to **Settings → Notifications → Snare** and verify:
- [ ] **Allow Notifications** is ON
- [ ] **Sounds** is ON
- [ ] **Badges** is ON
- [ ] **Show on Lock Screen** is ON
- [ ] **Show in Notification Center** is ON
- [ ] **Show as Banners** is set to "Temporary" or "Persistent"

### **2. Focus Mode Check**
- [ ] **Control Center**: Swipe down and check if Focus mode is active
- [ ] **Settings → Focus**: Check if any Focus mode is blocking notifications
- [ ] **Temporarily disable Focus** to test

### **3. App State Testing**
- [ ] **Put app in background** (swipe up and tap home or switch apps)
- [ ] **Lock the screen** (press power button)
- [ ] **Wait for notification** (notifications don't show when app is active)

### **4. In-App Notification Settings**
Go to **Settings → Notifications** in your app and verify:
- [ ] **Push Notifications** is enabled
- [ ] **Likes** is enabled
- [ ] **Comments** is enabled
- [ ] **Follows** is enabled

### **5. Test with Real Interaction**
- [ ] **Have friend like your content** (not test notification)
- [ ] **Have friend comment on your content**
- [ ] **Have friend follow you**
- [ ] **Check if notifications arrive**

### **6. Database Verification**
Run these SQL queries in Supabase:

```sql
-- Check if notifications are being created
SELECT 
    n.id,
    n.type,
    n.title,
    n.message,
    n.is_read,
    n.created_at
FROM notifications n
WHERE n.user_id = '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID
ORDER BY n.created_at DESC
LIMIT 10;

-- Check if device tokens exist
SELECT 
    udt.user_id,
    udt.device_token,
    udt.created_at
FROM user_device_tokens udt
WHERE udt.user_id = '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID;
```

### **7. Edge Function Logs**
- [ ] **Check Supabase Dashboard → Edge Functions → Logs**
- [ ] **Look for errors** in send-push-notification function
- [ ] **Check if function is being called** when friend interacts

### **8. Real Device vs Simulator**
- [ ] **Use real device** (not simulator)
- [ ] **Simulator doesn't support push notifications**

## 🚨 **Common Issues & Solutions**

### **Issue: Notifications work in tests but not real interactions**
**Possible Causes:**
1. **Social interaction triggers not firing**
2. **Database triggers not working**
3. **Edge function not being called**

**Solutions:**
1. Check if your friend's actions are actually creating database records
2. Verify database triggers are set up correctly
3. Check edge function logs for errors

### **Issue: Badge count increases but no notifications**
**Possible Causes:**
1. **Notifications are being sent but not displayed**
2. **iOS settings blocking display**
3. **App state preventing banners**

**Solutions:**
1. Check iOS notification settings
2. Put app in background
3. Check Focus mode

### **Issue: No notifications at all**
**Possible Causes:**
1. **Device token not registered**
2. **Edge function not deployed**
3. **APNs configuration issues**

**Solutions:**
1. Re-run device token registration
2. Redeploy edge function
3. Check APNs setup

## 📱 **Quick Test**

Try this quick test:
1. **Put app in background**
2. **Lock screen**
3. **Have friend like your content**
4. **Wait 10-30 seconds**
5. **Check for notification**

## 🔧 **If Still Not Working**

If notifications still don't work after all checks:
1. **Check Supabase edge function logs**
2. **Verify database triggers are working**
3. **Test with a different device**
4. **Check if friend's actions are actually creating database records** 