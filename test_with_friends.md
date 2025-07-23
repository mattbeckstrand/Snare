# Testing Push Notifications with Friends

## 🧪 **Testing Checklist**

### **Prerequisites (Your Friend Needs)**
- [ ] iPhone with iOS 14+ 
- [ ] Snare app installed
- [ ] Account created and signed in
- [ ] Notification permissions granted
- [ ] Notifications enabled in app settings
- [ ] Notifications enabled in iOS Settings

### **Test Scenarios**

#### **Test 1: Like Notifications**
1. **Friend creates a review** (or you create one for them)
2. **You like their review** from your account
3. **Friend should receive notification**: "You liked their review"

#### **Test 2: Comment Notifications**
1. **Friend creates a review**
2. **You comment on their review**
3. **Friend should receive notification**: "You commented on their review"

#### **Test 3: Follow Notifications**
1. **You follow your friend**
2. **Friend should receive notification**: "You started following them"

#### **Test 4: Repost Notifications**
1. **Friend creates a review**
2. **You repost their review**
3. **Friend should receive notification**: "You reposted their review"

## 🔧 **Backend Setup Required**

Before testing, make sure your backend is set up:

### **1. Database Setup**
Run this in your Supabase SQL editor:
```sql
-- Copy and paste the contents of database_setup_push_notifications_safe.sql
```

### **2. Deploy Edge Function**
```bash
cd supabase
supabase functions deploy send-push-notification
```

### **3. Verify Device Tokens**
Check if your friend's device token is stored:
```sql
-- Run this in Supabase SQL editor (replace with friend's user ID)
SELECT * FROM user_device_tokens WHERE user_id = 'FRIEND_USER_ID';
```

## 🚨 **Common Issues & Solutions**

### **Issue: Friend doesn't receive notifications**
**Check these:**
1. **Device token stored?** Run the SQL query above
2. **Notifications enabled?** Check both app and iOS settings
3. **Backend working?** Check edge function logs
4. **Real device?** Push notifications don't work in simulator

### **Issue: "No device tokens found"**
**Solution:**
- Friend needs to open the app and grant notification permissions
- Device token should be automatically stored

### **Issue: Edge function errors**
**Solution:**
- Check Supabase function logs: `supabase functions logs send-push-notification`
- Verify APNs configuration (if using production)

## 🎯 **Quick Test Steps**

### **For You (Sender):**
1. **Open your app**
2. **Find your friend's content** (review, discovery, etc.)
3. **Perform an action** (like, comment, follow, repost)
4. **Check console logs** for success messages

### **For Your Friend (Receiver):**
1. **Make sure app is installed and signed in**
2. **Grant notification permissions**
3. **Enable notifications in app settings**
4. **Wait for notification** when you perform actions

## 📱 **Testing Tips**

### **Best Practices:**
- **Test on real devices** (not simulators)
- **Test with different notification types**
- **Check both foreground and background notifications**
- **Verify badge counts update correctly**

### **Debug Information:**
- **Check console logs** for device token registration
- **Check Supabase logs** for edge function execution
- **Check iOS notification settings** for the app

## 🎉 **Success Indicators**

When everything works correctly:
- ✅ Friend receives push notification on their device
- ✅ Notification shows correct content and action
- ✅ Badge count updates on app icon
- ✅ Tapping notification opens the relevant content
- ✅ No errors in console or backend logs

## 🚀 **Next Steps After Testing**

Once testing is successful:
1. **Deploy to production** (if not already)
2. **Set up APNs production certificates**
3. **Monitor notification delivery rates**
4. **Gather user feedback on notification preferences** 