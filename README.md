# Calories

A native iPhone food diary. The diary is stored locally; meal analysis requires signing in. Optional ChatGPT analysis uses your own eligible ChatGPT account and sends the submitted meal content to OpenAI; eligibility and account limits can vary. Do not share credentials or configure the original author's account. Start without the optional Camera Shortcut.

## Build and install on your iPhone

- Use a Mac with Xcode 27 or newer (tested with Xcode 27.2) and an iPhone on iOS 26 or newer.
- Open `Calories.xcodeproj`. The generated project is included. XcodeGen is only necessary if changing `project.yml`.
- Sign in with **your** Apple Account under Xcode → Settings → Accounts. Under Signing & Capabilities, select your own team and enable automatic signing for both **Calories** and **CaloriesActivity**. Replace `org.example.Calories` with a unique bundle identifier you control; the extension identifier must be that exact identifier followed by `.Activity`. Keep the chosen identifiers for future installs to preserve local data. If you regenerate, make the equivalent edits in `project.yml`.
- Connect and unlock your iPhone, approve trust and Developer Mode if prompted, select it as the run destination, and use Product → Run. Login, pairing, trust, signing, and device prompts require the owner's participation. An unsigned build is not installable on an iPhone.
- The default build does **not** request HealthKit, so Personal Team users can try basic development signing. Free Personal Team builds expire after seven days and need reinstalling under the same identifiers; other Apple limits may apply. Physical installation has not been verified on a friend's account.
- Health sync is intentionally off in this handoff. With a team eligible for HealthKit, add the HealthKit capability for the main target and add `CALORIES_HEALTHKIT` to its Active Compilation Conditions (or set both in `project.yml` before regeneration). The optional Apple Health setting stays hidden without that flag.

Simulator build:
```sh
xcodebuild -project Calories.xcodeproj -scheme Calories -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

[Shortcut setup](Docs/Shortcut-Setup.md) is optional. Do not send any nutrition data to Apple Health or ChatGPT during a build check; use synthetic examples if testing. This working copy was prepared for private sharing; no redistribution license is implied.
