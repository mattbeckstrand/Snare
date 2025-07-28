#!/bin/bash

echo "Testing Review Like Notification"
echo "================================"

# Replace with actual user ID and review ID
USER_ID="123e4567-e89b-12d3-a456-426614174000"
REVIEW_ID="456e7890-e89b-12d3-a456-426614174001"

curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"Someone liked your review!\",
    \"body\": \"@username liked your review of Album Name\",
    \"data\": {
      \"type\": \"review_like\",
      \"reviewId\": \"$REVIEW_ID\"
    }
  }"

echo ""
echo "Check your device for the notification!"
