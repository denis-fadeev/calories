# Meal logging

Connect Calories to ChatGPT from its settings. Meal analysis uses the connected ChatGPT plan.

- Tap the text button to describe a meal. Include portions or amounts when you know them.
- Tap the photo button to pick a photo. Analysis starts after selection.
- Tap the camera button to take a photo in Calories. Analysis starts when you accept the photo.
- To log photos from the system Camera automatically, install [Calories Camera (On-Device)](Shortcut-Setup.md). Calories checks the photo with Vision on the iPhone and starts nutrition analysis when the check passes.

The three buttons send the selected meal directly for analysis. Calories uses the time the meal was submitted. The system Camera automation preserves the original capture time. You can change that time later in the meal’s details.

Calories can hold a pending meal if analysis is interrupted after the app receives the input. Once a validated result is saved, it appears in the diary. An optional clarification in the meal’s details can refine the estimate. The same Camera photo is deduplicated even after its meal is deleted. Calories can write the saved nutrition to Apple Health after you grant access.

## Live Activity

When enabled, the card shows **Analyzing meal**, then **Adding meal**. After saving, it shows the meal name, its calories and the remaining or over-target balance. A **Review meal** prefix means you can open the meal to answer a clarification. A **Past meal** prefix indicates an older date. Tap the finished card to open the saved record. Live Activities use their own system permission. Logging continues if they are disabled.

## Rebuild the Camera shortcut

The generator reuses the Camera trigger and recent-photo query from `scripts/camera-shortcut.json`. It passes the original photo and date to **Analyze Camera Food**, which checks the photo locally before starting analysis. The old unified shortcut can still be built by omitting `--camera-only`.

```sh
python3 scripts/build-analysis-shortcuts.py --camera-only --output build/shortcuts/unsigned
shortcuts sign --mode anyone \
  --input 'build/shortcuts/unsigned/Calories Camera (On-Device).shortcut' \
  --output 'build/shortcuts/Calories Camera (On-Device).shortcut'
python3 scripts/test-analysis-shortcut.py
```

Import the signed file into Shortcuts on Mac and choose **Copy iCloud Link**. Set `ShortcutInstallation.cameraURL` to the verified link. Both generated files stay in the ignored `build/shortcuts/` directory.

For Camera automation troubleshooting, run your locally created shortcut manually on a recent non-sensitive photo before testing the automation.

### Shared apple artwork

The custom apple is drawn in `Design/Apple.svg` from the user-provided reference, with smooth Bézier curves, a detached leaf and two seed cutouts. It replaces the earlier WorkflowGlyphs outline. `scripts/generate-app-icon.swift` reads this SVG and generates the centered green-gradient apple on a transparent layer, a shared vector template (`MealApple`) and the full-color `Design/AppIcon.svg`. `scripts/generate-icon-catalog.swift` composites that apple on near-white and charcoal backgrounds for light and dark appearance. Xcode derives all system sizes. System app-icon masking supplies the rounded corners. The app, meal placeholders and widget use the same shape without a font dependency.
