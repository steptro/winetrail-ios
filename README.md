# WineTrail

A personal wine diary iOS app built with SwiftUI. Log your tastings, share with friends, chat with an AI sommelier, and track your wine journey.

## Features

### AI Sommelier
- **Chat Assistant** — Ask a wine assistant about pairings, grape varieties, regions, tasting, and storage; replies stream in live and render as Markdown
- **Conversations** — Start a fresh chat or reopen and resume a past conversation from the navbar
- **Pro-gated** — Available to WineTrail Pro subscribers, with a paywall for everyone else

### Journal
- **Log Tastings** — Record wine tastings with rating (1–5), notes, food pairing, occasion, price, vintage, date, photos, and location
- **Timeline** — Instagram-style feed of your tastings with infinite scroll and sorting (date added, tasting date, rating, last updated)
- **Edit & Delete** — Full edit wizard with photo management (add/delete photos)
- **Wine Search** — Search wines across local database and external providers
- **Create Wines** — Add your own wines when not found in search

### Social
- **Friends Feed** — See your friends' tastings with likes and comments
- **Friend Requests** — Send, accept, reject requests with real-time badge notifications
- **Likes & Comments** — Like tastings, view who liked, comment with pagination
- **User Search** — Find friends by username or display name

### Collection & Stats
- **Wines Collection** — Browse your wines with stats (times drunk, average rating), filterable by color and sortable
- **Wine Detail** — Rating trend chart, price history, tasting history
- **Stats Dashboard** — Color split, top regions/countries, average rating, weekly activity chart, price stats

- **Cellar** — Track the bottles you own (vintage, quantity, price, drink window, storage, notes), search and filter them, and drink a bottle without touching the journal. The AI Sommelier reads the cellar to suggest what to open

### Other
- **WineTrail Pro** — Subscription (via RevenueCat) that unlocks the AI Sommelier, with an in-app paywall
- **Push Notifications** — Real-time notifications for likes, comments, friend requests with deep link routing
- **Onboarding** — 3-slide carousel with username setup and inline availability validation
- **Profile** — Your stats and tastings on one screen, with a gear icon for Settings (edit display name/username, sign out, delete account (GDPR))
- **Photo Support** — Camera + library picker, up to 5 photos per tasting
- **GPS Tagging** — Tag tastings with your current location
- **Dark/Light Mode** — Full support with wine-themed accent colors

## Tech Stack

- **UI**: SwiftUI (iOS 18+)
- **Architecture**: MV with `@Observable` (Observation framework)
- **Networking**: Swift OpenAPI Generator (client generated from OpenAPI spec at build time)
- **Auth**: Firebase Authentication (Apple Sign-In, Email/Password)
- **Push Notifications**: Firebase Cloud Messaging with silent push for real-time updates
- **Subscriptions**: RevenueCat (`RevenueCat` + `RevenueCatUI` paywall)
- **AI Sommelier**: server-side streaming (SSE) rendered as Markdown
- **Logging**: Datadog (production) + console (debug)
- **Maps**: MapKit
- **Charts**: Swift Charts

## Project Structure

```
WineTrail/
├── App/                    # App entry point, AppState, SocialState, DeepLink, MainTabView
├── DesignSystem/           # Theme, colors, reusable components (TastingCard, RatingView, etc.)
├── Extensions/             # Error+Cancellation helper
├── Features/
│   ├── Auth/               # Authentication views and view model
│   ├── Cellar/             # Cellar list, add/edit forms, item detail
│   ├── Discover/           # AI Sommelier chat, chat model, conversations list
│   ├── LogTasting/         # Log new tasting flow (search, form, photo picker, camera)
│   ├── Map/                # Map visualization
│   ├── Onboarding/         # First-time user onboarding with username setup
│   ├── Profile/            # Profile + tastings, Settings screen, account deletion
│   ├── Social/             # Social feed, friends, comments, likes, add friend
│   ├── Stats/              # Statistics dashboard with charts
│   ├── Timeline/           # Tastings timeline with detail/edit views
│   └── Wines/              # Wine collection list, detail, and wine search
├── Generated/              # Type aliases, helpers, and extensions for generated OpenAPI types
├── Models/                 # App-level models (PagedResult, Notifications, etc.)
├── Resources/              # OpenAPI spec, generator config, assets
├── Services/               # API client, auth middleware, retry middleware, domain services
└── Supporting/             # Info.plist, entitlements, GoogleService-Info
```

## Setup

### Prerequisites

- Xcode 16+ with iOS 18 SDK
- A Firebase project with Authentication and Cloud Messaging enabled
- The backend API running (defaults to `https://winetrail-app.com`)

### Configuration

1. Clone the repository
2. Place your `GoogleService-Info.plist` in `WineTrail/Supporting/`
3. Create `WineTrail/Supporting/Secrets.xcconfig` with:
   ```
   DATADOG_CLIENT_TOKEN = your_datadog_token
   ```
4. Open `WineTrail.xcodeproj` in Xcode
5. Wait for Swift Package Manager to resolve dependencies
6. Build and run on a simulator or device

### Dependencies (via SPM)

- [Firebase iOS SDK](https://github.com/firebase/firebase-ios-sdk) — Auth, Messaging
- [Swift OpenAPI Generator](https://github.com/apple/swift-openapi-generator) — API client code generation
- [Swift OpenAPI URLSession](https://github.com/apple/swift-openapi-urlsession) — Transport layer
- [RevenueCat (purchases-ios)](https://github.com/RevenueCat/purchases-ios) — Subscriptions and paywall (`RevenueCat` + `RevenueCatUI`)
- [Datadog iOS SDK](https://github.com/DataDog/dd-sdk-ios) — Logging

## API

The app consumes a REST API defined in `WineTrail/Resources/openapi.json`. The Swift client is generated at build time by the Swift OpenAPI Generator build plugin. Never edit the spec manually — always fetch from the server:

```bash
curl -s https://winetrail-app.com/v3/api-docs -o WineTrail/Resources/openapi.json
```

## Architecture Notes

- **Pull-to-refresh** uses `await Task { }.value` pattern to prevent SwiftUI structured concurrency cancellation
- **Retry middleware** retries GET requests up to 2 times with exponential backoff on transient failures
- **Optimistic updates** on likes with rollback on API failure
- **SocialState** is a shared observable for pending friend request count, synced via silent push + NotificationCenter
- **Deep linking** from push notifications routes to tasting detail or friends screen

## License

Private project.
