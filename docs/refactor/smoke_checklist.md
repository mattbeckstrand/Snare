# Refactor Smoke Checklist

Run this checklist for every refactor PR that touches UI/feed/profile.

## Home Feed
1. Open app and verify Home feed loads.
2. Pull-to-refresh and verify feed updates without errors.
3. Confirm no duplicate/error banners from normal refresh path.

## Profile
1. Open current user profile and another user profile.
2. Switch tabs (favorites/reviews/replies/history-related sections) and confirm content renders.
3. Confirm profile share action opens iOS share sheet.

## Review Surfaces
1. Open review detail from feed/profile.
2. Confirm review text/rating/comments render.
3. Confirm empty states render without crashes.

## Discovery/Scenarios
1. Open discovery and scenario list.
2. Open scenario detail.
3. Confirm submission list renders and winner-selection mode still responds.

## Regression Notes
Record:
1. Build/test command used.
2. Devices/simulator used.
3. Pass/fail per section.
4. Any logs/screenshots for failures.
