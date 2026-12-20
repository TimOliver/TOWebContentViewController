# CHANGELOG
All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](http://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](http://semver.org/spec/v2.0.0.html).

## 2.0.0 - 2026-12-20

### Added
- Swift Package Manager support.
- Links to anchors on the same page now scroll to them, instead of doing nothing.
- `mailto:`, `tel:` and `sms:` links are now opened by the system.
- `webView` is now created on first access, so it can be configured before the view loads.
- Unit tests, in both Objective-C and Swift.

### Changed
- Minimum deployment target is now iOS 15.0.
- Removed CocoaPods support.
- The localizations moved to `TOWebContentViewController/Resources`.
- `URL` and `baseURL` are now nullable, since they are nil for HTML strings and online content respectively.
- `{{AppCurrentYear}}` is now always the Gregorian year.
- Replaced deprecated APIs (`UIActivityIndicatorViewStyleWhiteLarge`, the pre-iOS 10 `openURL:` fallback).
- Social media links now open the Twitter, Facebook or Instagram app through its universal link, falling back to the web page, so apps no longer need to list `LSApplicationQueriesSchemes`.

### Removed
- The "Open in Tweetbot" option, since Tweetbot has been discontinued.

### Fixed
- A crash when the HTML contained a `{{` without a matching `}}` (eg, in an inline script).
- A stray `{{` preventing a template tag that followed it from being replaced.
- A hang, and a black background, when a local HTML file couldn't be read.
- Local HTML files saved as UTF-16 not loading.
- `data-bgcolor` parsing reading past the end of a buffer, crashing when the attribute was near the end of the document, and treating invalid colors as black.
- Changing `setsTitleFromContent` after the view loaded having no effect.
- The page title observer not being removed when the controller was deallocated.
- The `webView` property being missing when the library was imported into Swift.
- The loading indicator not matching dynamic (eg, dark mode) background colors.
- Setting `defaultBackgroundColor` back to nil making the background transparent instead of white.

## 1.0.2 - 2022-01-23

### Changed
- Updated the example project for Xcode 13.
- Added CI with GitHub Actions.

## 1.0.1 - 2018-11-03

### Changed
- Documentation updates.

## 1.0.0 - 2018-11-03
- Initial release.
