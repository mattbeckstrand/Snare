#!/bin/bash

echo "Testing New Follower Notification"
echo "================================="

# Replace with actual user ID
USER_ID="123e4567-e89b-12d3-a456-426614174000"

curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"New Follower!\",
    \"body\": \"@username started following you\",
    \"data\": {
      \"type\": \"new_follower\",
      \"followerId\": \"456e7890-e89b-12d3-a456-426614174001\"
    }
  }"

echo ""
echo "Check your device for the notification!"
