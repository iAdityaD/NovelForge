### Technical Architecture & Engineering Specification: Moe Browser / MangaPin-Inspired Universal Reader

This document describes how a browser-first manga, manhwa and novel reading application should work, from website discovery and content detection to extraction, rendering, library management, synchronization and offline reading.

It uses three levels of technical certainty:

* Documented behaviour: Features publicly associated with Moe Browser (formerly MangaPin).

* Engineering inference: Likely implementation techniques based on the observable behaviour.

* Recommended architecture: Technologies, algorithms and improvements I would choose when building an equivalent or more capable system.

The objective is not to claim knowledge of Moe Browser's private source code. Where its implementation is unknown, I will explicitly propose an engineering solution rather than present an assumption as fact.

# 1. Project Overview

## 1.1 Concept

Build a universal, browser-first manga, manhwa, webtoon, comic and novel reading application.

The application should allow users to visit almost any compatible reading website through an integrated browser. Instead of forcing users to use a predefined catalogue or install source-specific extensions, the application should intelligently understand the website and transform its content into a standardized reading experience.

The application should support:

- Manga (Japanese comics).
- Manhwa (Korean comics).
- Manhua (Chinese comics).
- Webtoons and vertical comics.
- Western comics.
- Light novels.
- Web novels.
- Anime and video tracking as a possible extended feature.

The central philosophy is:

**The user chooses the website. The application understands the website. The reader provides a consistent experience.**

## 1.2 Reference application: Moe Browser

Moe Browser, formerly MangaPin, publicly advertises:

- Automatic reader-mode detection.
- Website analysis without requiring individual source extensions.
- Manga and novel reading.
- Library management.
- Reading progress tracking.
- New chapter notifications.
- Offline downloads.
- External tracker integration.
- Bulk migration.
- Reading statistics.
- Cloud backups and multi-device synchronization under premium features.

Official references:
- https://mangapin.com/
- https://moebrowser.com/
- https://play.google.com/store/apps/details?id=com.endyq.trackkun

Its internal implementation is not publicly established by these descriptions. Therefore, the architecture below is a proposed implementation that reproduces its observable capabilities and adds improvements.

# 2. Core Architectural Philosophy

Traditional manga applications generally use source-specific integrations.

For example:

1. A developer integrates Website A.
2. The developer writes a scraper for Website A.
3. The application extracts manga information.
4. The application displays the extracted information.
5. If Website A changes its HTML structure, the scraper may break.
6. The developer updates the integration.

This approach creates a maintenance problem as the number of websites increases.

The proposed system should instead use a hybrid architecture:

1. Universal browser engine.
2. Automatic website analysis.
3. Generic content detection.
4. Generic content extraction.
5. Optional website-specific compatibility adapters.
6. Standardized reader engine.

The system should not assume that every website has the same HTML structure.

It should learn to recognize common content patterns and provide a compatibility layer for unusual websites.

## 2.1 Three levels of compatibility

The application should support three compatibility levels.

**Level 1: Generic automatic detection**

The application analyzes the current website and identifies manga, chapter, image and novel content without requiring predefined integration.

**Level 2: Intelligent compatibility adapters**

When generic detection is insufficient, the application uses a site-specific adapter.

Adapters should be automatically selected based on domain and page characteristics.

**Level 3: User-assisted configuration**

If neither method works, users can manually identify:

- Manga title.
- Chapter list.
- Chapter content.
- Image container.
- Next and previous chapter links.

The application should remember the configuration for that website.

This layered approach provides better real-world compatibility than relying exclusively on either generic scraping or manually maintained source integrations.

# 3. Overall System Architecture

The application should be divided into independent modules.

## 3.1 Main components

1. Browser Engine
2. Website Analysis Engine
3. Content Detection Engine
4. Content Extraction Engine
5. Website Compatibility Engine
6. Universal Reader Engine
7. Manga and Novel Metadata Manager
8. Library Manager
9. Reading Progress Manager
10. Update Detection Engine
11. Download Manager
12. Ad and Tracker Blocking Engine
13. External Tracker Integration
14. Statistics Engine
15. Local Database
16. Cloud Synchronization Service
17. Notification Manager

## 3.2 System workflow

User opens a website.

↓

Browser loads the website.

↓

Website Analysis Engine observes the page.

↓

Content Detection Engine evaluates page characteristics.

↓

The system classifies the page:

- Manga details page.
- Chapter page.
- Novel details page.
- Novel chapter page.
- Search page.
- Ordinary webpage.
- Unknown content.

↓

Content Extraction Engine extracts available information.

↓

Normalization Engine converts extracted information into a standard internal format.

↓

Reader Engine displays the content using the appropriate layout.

↓

Library and Progress Managers save user activity.

The entire process should work locally whenever possible.

Cloud services should be optional and primarily responsible for synchronization, backups and remote notifications.

# 4. Browser Engine

## 4.1 Purpose

The browser is the foundation of the entire application.

It must load websites normally while allowing the application to inspect the webpage and communicate with its analysis engine.

The browser should support:

- Multiple tabs.
- Browser history.
- Bookmarks.
- URL navigation.
- JavaScript execution.
- Cookies and sessions.
- Website storage.
- Image loading.
- Downloads.
- Redirect handling.
- Desktop and mobile website modes.
- Private browsing.
- Website permissions.

The user must be able to browse normally without reader mode interfering with ordinary websites.

## 4.2 Recommended technologies

For a cross-platform mobile application:

**Flutter + native WebView integration**

Recommended components:

- Flutter for application UI.
- `flutter_inappwebview` for advanced browser integration.
- Android WebView on Android.
- WKWebView on iOS.
- JavaScript communication channels between browser and application.

An alternative is native Kotlin and Swift development, which provides more direct control over platform-specific browser behaviour but increases development and maintenance costs.

React Native WebView is another option, although advanced browser-management capabilities may require additional native modules.

## 4.3 Browser isolation

Never give arbitrary website JavaScript unrestricted access to the application's database, filesystem or authentication tokens.

Use a restricted communication bridge.

For example:

Website JavaScript → Browser analysis bridge → Application service → Local database.

Only predefined messages should be accepted.

Examples:

- PAGE_ANALYZED
- CONTENT_DETECTED
- CHAPTER_DETECTED
- READER_REQUESTED
- PROGRESS_UPDATED

Validate every incoming message.

On Android, use secure message channels and restrict any JavaScript interfaces. On iOS, use WKScriptMessageHandler with explicit message validation.

## 4.4 Website lifecycle monitoring

Websites are not always static.

Some websites use:

- Single Page Applications.
- AJAX requests.
- Infinite scrolling.
- Lazy-loaded images.
- Dynamic chapter navigation.
- JavaScript-generated content.

Therefore, analyzing the page only once is insufficient.

Recommended technologies and algorithms:

| Requirement | Recommended technology |
|---|---|
| DOM observation | MutationObserver |
| Navigation detection | History API instrumentation |
| URL changes | popstate and navigation events |
| Dynamic content | MutationObserver |
| Delayed analysis | Debounced task queue |
| Page state | Lightweight state machine |
| Script communication | JavaScript message bridge |

The system should re-analyze the webpage when significant changes occur.

It must avoid analyzing the entire DOM on every small mutation. Instead, batch mutations and inspect only relevant regions.

# 5. Website Analysis Engine

This is one of the most important components.

Its job is to understand what type of content the user is currently viewing.

For example:

A user visits:

`example.com/manga/solo-leveling/chapter-10`

The application should determine that the page probably contains a manga chapter.

However, URL patterns alone are not sufficient.

Another website might use:

`example.com/read?id=1045`

The application should still be able to recognize the chapter.

## 5.1 Analysis pipeline

The engine should collect several types of information.

**A. URL analysis**

Inspect:

- Domain.
- URL path.
- Query parameters.
- URL keywords.
- Navigation structure.

Potential keywords include:

- manga
- chapter
- comic
- read
- novel
- episode
- volume

Use URL patterns as supporting evidence, not as the only classification method.

**B. DOM structure analysis**

Inspect:

- Heading elements.
- Image elements.
- Image dimensions.
- Image containers.
- Paragraph density.
- Link structures.
- Navigation elements.
- Breadcrumbs.
- Page metadata.
- Structured data.

Useful technologies:

- JavaScript DOM APIs.
- CSS selectors.
- XPath.
- Open Graph metadata.
- JSON-LD structured data.

**C. Image analysis**

Identify potential comic pages using:

- Image dimensions.
- Aspect ratio.
- Image area.
- Image container structure.
- Number of images.
- Image sequence.
- Image loading state.

For example, a page containing 45 vertically ordered images inside one main content container is a strong candidate for a webtoon chapter.

However, image count alone must never determine classification.

**D. Text analysis**

Identify whether the page contains:

- Long-form prose.
- Chapter headings.
- Dialogue.
- Image captions.
- Manga metadata.
- Navigation links.

For novels, paragraph density and text structure are important signals.

## 5.2 Content classification algorithm

Recommended first implementation: a weighted heuristic classifier.

Example features:

| Feature | Example score |
|---|---:|
| URL contains chapter keyword | +10 |
| Page contains a chapter heading | +15 |
| Main content contains multiple large images | +25 |
| Images share a common container | +20 |
| Page has previous/next chapter links | +10 |
| Page contains novel-like text | +20 |
| Page contains a manga title heading | +10 |

These are illustrative weights, not universal constants.

The engine calculates a confidence score for different content classes.

For example:

- Manga chapter: 88%
- Novel chapter: 6%
- Ordinary webpage: 6%

If confidence exceeds the configured threshold, automatic reader mode can activate.

If confidence is uncertain, show a small suggestion:

"Possible manga chapter detected. Open reader mode?"

The user must retain the ability to disable automatic detection.

## 5.3 Future machine-learning improvement

Once sufficient anonymized and permission-based training examples are available, introduce a lightweight classifier.

Possible approaches:

- Logistic Regression.
- Random Forest.
- Gradient Boosted Trees.
- Small neural network.

Input features could include:

- Image count.
- Image dimensions.
- Text density.
- Heading structure.
- DOM depth.
- URL characteristics.
- Navigation structure.

Recommendation: Start with heuristic detection. A machine-learning model is not necessary for the first version.

A model trained on real detection failures can improve ambiguous cases later.

Do not upload users' browsing history or website content for model training without explicit consent.

# 6. Content Extraction Engine

Once a page has been classified, the application must extract the relevant content.

This is different from simply displaying the original webpage.

The extraction engine should convert different website structures into a common data model.

## 6.1 Manga chapter extraction

Consider three websites.

Website A:

- One image per page.
- Images stored in a div container.

Website B:

- Vertical comic images.
- Images loaded through lazy loading.

Website C:

- Images stored in nested containers.
- Image URLs generated through JavaScript.

All three should produce the same internal representation.

Recommended extraction sequence:

1. Identify the primary content container.
2. Identify image candidates.
3. Remove irrelevant icons, banners and advertisements.
4. Resolve `src`, `currentSrc` and `srcset`.
5. Identify lazy-loaded images.
6. Preserve image order.
7. Detect duplicates.
8. Validate image dimensions and loading state.
9. Create a chapter object.
10. Pass the result to the reader engine.

### Image candidate scoring

A candidate image can be evaluated using:

- Image width.
- Image height.
- Aspect ratio.
- Natural dimensions.
- Parent container.
- Nearby text.
- Position in the page.
- Relationship with other images.

A simple heuristic:

`Score = ImageArea + ContainerRelevance + SequenceConsistency + DimensionConfidence`

Use normalized scores in an actual implementation.

The extraction engine should distinguish comic images from:

- Advertisements.
- Logos.
- Profile pictures.
- Navigation icons.
- Related manga thumbnails.
- Decorative backgrounds.

### Image ordering

Image order must be preserved carefully.

Possible signals:

- DOM order.
- Explicit page numbers.
- Image filename numbering.
- Chapter-specific attributes.
- CSS layout position.

Do not sort images alphabetically unless there is evidence that the website uses alphabetical ordering.

For numbered filenames, use natural numeric sorting rather than ordinary string sorting.

Example:

1.jpg, 2.jpg, 10.jpg

Correct order:

1, 2, 10.

Not:

1, 10, 2.

If the website's reading direction is right-to-left, preserve the page sequence and apply the appropriate reader navigation direction.

## 6.2 Lazy-loaded images

Some websites do not immediately load all images.

They may use:

- `data-src`
- `data-original`
- `data-lazy-src`
- `srcset`
- IntersectionObserver
- JavaScript-generated image URLs

Recommended implementation:

1. Observe the chapter container.
2. Scroll through it when necessary.
3. Wait for image-loading events.
4. Collect resolved image sources.
5. Verify that images are actually loaded.
6. Maintain their original order.

Use IntersectionObserver and MutationObserver where appropriate.

Avoid aggressive scrolling that triggers unnecessary network requests or disrupts the user's browsing session.

## 6.3 Novel extraction

Novel websites require a different extraction pipeline.

The engine should identify:

- Chapter title.
- Main text container.
- Paragraphs.
- Headings.
- Inline images.
- Page navigation.
- Previous and next chapter links.

Recommended technology:

**Mozilla Readability**

Readability is a useful starting point for extracting the primary readable content from article-like webpages.

Additional tools:

- DOMParser.
- HTML sanitization.
- CSS selector analysis.
- Paragraph scoring.
- Text density analysis.

Readability should not be treated as a complete novel extraction solution. Novel websites often use unusual layouts, chapter navigation and custom HTML structures.

Build a novel-specific extraction layer around it.

The output should be clean structured text with the original paragraph and heading hierarchy preserved.

# 7. Website Compatibility Engine

Generic extraction will not work perfectly on every website.

This is where the compatibility engine becomes important.

## 7.1 Why it is necessary

Some websites:

- Load images through encrypted or temporary URLs.
- Use complex JavaScript rendering.
- Have unusual image containers.
- Use custom chapter navigation.
- Require authentication.
- Change their DOM structure frequently.
- Use APIs that are not exposed directly in the webpage.

A completely generic scraper will struggle with these cases.

## 7.2 Recommended hybrid architecture

Build two independent extraction paths.

**Path A: Universal extractor**

Uses generic DOM analysis, image detection, metadata extraction and content heuristics.

**Path B: Website adapter**

Uses a site-specific extraction configuration when generic extraction fails.

An adapter should define:

- Domain matching rules.
- Manga title selectors.
- Chapter list selectors.
- Chapter content selectors.
- Image selectors.
- Pagination rules.
- Next chapter selector.
- Previous chapter selector.
- Novel text selector.

The adapter should be configuration-driven rather than hardcoded throughout the application.

Example conceptual configuration:

```json
{
  "domain": "example.com",
  "mediaType": "manga",
  "selectors": {
    "title": "h1.manga-title",
    "chapterList": ".chapter-list a",
    "chapterContent": ".reader-content",
    "images": ".reader-content img",
    "nextChapter": ".next-chapter"
  }
}
```

This is an illustrative configuration, not a real website integration.

## 7.3 Adapter selection algorithm

Use:

1. Domain matching.
2. Page structure fingerprinting.
3. Adapter version matching.
4. Confidence scoring.
5. Generic extraction fallback.

A site-specific adapter should not be trusted merely because its domain matches.

Verify that expected content elements actually exist.

## 7.4 Adapter maintenance

Provide a modular adapter system.

Each adapter should be independently versioned and testable.

Store:

- Adapter ID.
- Domain.
- Version.
- Compatibility status.
- Last successful test.
- Supported content types.
- Known limitations.

The application should be able to update adapter configurations without requiring a complete application update.

Do not allow remotely delivered adapter code to gain unrestricted access to the application.

Use a restricted configuration format, validation and sandboxed execution.

# 8. Metadata Normalization Engine

Different websites may refer to the same manga using different names.

For example:

- Solo Leveling
- Only I Level Up
- 나 혼자만 레벨업

The application should attempt to identify that these entries represent the same work.

## 8.1 Metadata fields

A normalized title should contain:

- Internal ID.
- Original title.
- Alternative titles.
- Author.
- Artist.
- Description.
- Cover image.
- Genres.
- Release status.
- Language.
- Source website.
- Source-specific identifier.
- Media type.

## 8.2 Matching algorithm

Use a combination of:

1. Exact title matching.
2. Normalized title matching.
3. Alternative title matching.
4. Author matching.
5. External identifier matching.
6. Fuzzy string similarity.

Recommended algorithms:

- Unicode normalization.
- Case folding.
- Levenshtein distance.
- Jaro-Winkler similarity.
- Token-based similarity.

Do not merge titles automatically based on title similarity alone.

For uncertain matches, show the user a confirmation.

Maintain source-specific identities even after merging entries into one canonical title.

# 9. Universal Reader Engine

This is the central presentation layer.

It should receive standardized content rather than understanding individual websites.

## 9.1 Manga reader

Required features:

- Single-page mode.
- Double-page mode.
- Continuous vertical scrolling.
- Horizontal page navigation.
- Right-to-left reading.
- Left-to-right reading.
- Zoom.
- Fullscreen.
- Auto-scroll.
- Brightness controls.
- Background customization.
- Page preloading.
- Reading position restoration.

Recommended image rendering technologies:

- Flutter image rendering.
- Native image caching.
- Custom scroll views.
- Image providers.
- Disk cache.

Use lazy rendering so the application does not load hundreds of full-resolution images into memory simultaneously.

## 9.2 Manhwa reader

Manhwa should support continuous vertical reading.

Important features:

- Smooth scrolling.
- Adaptive image sizing.
- Progressive loading.
- Automatic next-chapter loading.
- Scroll-position restoration.
- Image prefetching.
- Reading progress calculation.

Do not treat all comics as vertical webtoons.

Allow users to switch between vertical and paginated modes.

## 9.3 Novel reader

Required features:

- Adjustable font size.
- Font family selection.
- Line spacing.
- Paragraph spacing.
- Text alignment.
- Background themes.
- Reading width.
- Bookmarking.
- Chapter navigation.
- Text selection.
- Dictionary integration.
- Translation integration as an optional feature.

Use a structured document model rather than storing only rendered HTML.

## 9.4 Reader rendering architecture

Separate the following:

- Content model.
- Reader preferences.
- Layout engine.
- Rendering engine.
- Navigation controller.
- Progress controller.

This allows new reading modes to be added without rewriting the extraction engine.

# 10. Library Management System

The library should be independent of the original website.

Users should be able to save titles from different websites into one collection.

## 10.1 Library functionality

- Add and remove titles.
- Create custom lists.
- Categorize manga and novels.
- Add tags.
- Search the library.
- Filter by status.
- Sort by latest activity.
- View reading progress.
- Identify unread chapters.
- Manage duplicate source entries.
- Pin favourites.

Suggested reading statuses:

- Reading.
- Completed.
- On hold.
- Dropped.
- Plan to read.

## 10.2 Data model

A title should not be directly tied to one website.

Use three independent entities:

**Canonical Title**

Represents the actual manga, manhwa or novel.

**Source Entry**

Represents a specific website's version of the title.

**User Library Entry**

Represents the user's relationship with the title.

This is important because the same title may be available on multiple websites.

The user should be able to migrate from one source to another without losing reading history.

# 11. Reading Progress Engine

The application should automatically save reading progress.

For manga:

- Last completed chapter.
- Current chapter.
- Current page.
- Scroll position.
- Reading direction.
- Completion status.

For novels:

- Current chapter.
- Paragraph position.
- Scroll offset.
- Completion status.

## 11.1 Progress algorithm

For vertical reading, use the visible content position relative to the total scrollable content.

For paginated reading, use:

`Progress = CurrentPage / TotalPages`

For novels, store a stable content position rather than only a raw pixel offset.

A more reliable implementation uses:

- Chapter identifier.
- Stable paragraph or page identifier.
- Character offset.
- Scroll offset as a fallback.

Save progress periodically and when:

- User navigates away.
- User closes a tab.
- Application enters the background.
- Chapter changes.
- User manually marks a chapter complete.

Use debouncing to prevent excessive database writes.

# 12. Update Detection Engine

The application should detect new chapters without requiring the user to manually visit every website.

This is one of the more difficult components.

## 12.1 Update checking workflow

1. Retrieve titles in the user's library.
2. Identify their source entries.
3. Determine the last known chapter.
4. Visit the source title page when permitted.
5. Extract the current chapter list.
6. Normalize chapter identifiers.
7. Compare against stored chapter history.
8. Identify new chapters.
9. Update the library.
10. Notify the user.

## 12.2 Recommended comparison algorithms

Use:

- Stable source chapter IDs.
- Normalized chapter numbers.
- Chapter title comparison.
- Canonical URLs.
- Content fingerprints where appropriate.

Do not compare chapter numbers alone.

Websites may publish:

- Chapter 10.
- Chapter 10.5.
- Chapter 10 Part 2.
- Special chapters.
- Side stories.
- Translated versions.

Use a normalized chapter identity model.

## 12.3 Scheduling

On mobile, background execution is restricted.

Recommended technologies:

- Android WorkManager.
- iOS BackgroundTasks.
- Firebase Cloud Messaging or another push service.
- Server-side scheduled jobs for optional cloud update monitoring.

Use adaptive checking intervals.

For example:

- Recently active titles: more frequent checks.
- Inactive titles: less frequent checks.
- Frequently updated titles: prioritized checks.

Respect website rate limits, robots policies where applicable, and user permissions.

Do not continuously crawl websites.

# 13. Download and Offline Engine

Users should be able to download chapters for offline reading.

## 13.1 Download workflow

1. User selects a title.
2. User opens its download manager.
3. Application retrieves the chapter list.
4. User selects individual chapters or a range.
5. Download manager queues image or text resources.
6. Resources are downloaded.
7. Integrity is verified.
8. Metadata is stored.
9. Download status is updated.
10. Chapter becomes available offline.

## 13.2 Recommended technologies

- Native download APIs.
- Flutter background task management.
- SQLite.
- Local filesystem.
- SHA-256 checksums.
- Image format validation.
- Retry queues.

## 13.3 Download manager features

- Pause and resume.
- Retry failed downloads.
- Download prioritization.
- Storage limits.
- Automatic cleanup.
- Per-title download management.
- Wi-Fi-only mode.
- Download progress.
- Batch downloads.

Use bounded concurrency.

Downloading 100 images simultaneously can overwhelm the server and the device.

A reasonable starting point is a small configurable number of parallel downloads, adjusted according to device and network performance.

Respect copyright, website terms and access restrictions. Do not bypass DRM, paywalls or authentication controls.

# 14. Ad and Tracker Blocking Engine

Moe Browser advertises built-in ad blocking.

A similar implementation can use established filter-list technologies.

Recommended approach:

- EasyList-compatible filtering.
- EasyPrivacy-compatible filtering.
- URL filtering.
- DNS-level blocking where appropriate.
- Domain allowlists.
- Per-site blocking controls.

Possible implementation technologies:

- Adblock Plus filter syntax.
- uBlock-compatible rule concepts.
- Native WebView request interception.
- Custom URL filtering engine.

The blocking engine must distinguish between:

- Advertisements.
- Tracking scripts.
- Essential website scripts.
- Manga images.
- Authentication resources.
- Chapter-loading APIs.

Aggressive blocking can break websites.

Provide:

- Global ad blocking.
- Per-website blocking.
- Temporary disable option.
- User allowlists.
- Blocked-request diagnostics.

# 15. External Tracker Integration

Users often maintain reading lists on services such as:

- MyAnimeList.
- AniList.
- MangaUpdates.
- ComicK, where supported.

Build independent integration modules for each service.

## 15.1 Integration workflow

1. User selects a tracker.
2. User authorizes the application.
3. Application obtains the required access token.
4. User's library is matched with tracker entries.
5. Reading progress is mapped.
6. Updates are synchronized according to the integration's supported capabilities.

Use OAuth 2.0 where supported.

Never store client secrets in the mobile application.

For APIs that support only one-way synchronization, clearly indicate the direction.

For example:

Local library → External tracker.

Do not assume every external service provides full read/write access.

# 16. Statistics Engine

Provide useful reading statistics.

Possible measurements:

- Total reading time.
- Total chapters read.
- Total pages read.
- Total novels completed.
- Reading streak.
- Daily activity.
- Monthly reading activity.
- Genre distribution.
- Favourite titles.
- Reading history.

Use local event records and aggregate them into statistics.

Do not calculate reading time simply from the time a chapter remains open.

Use activity detection to distinguish actual reading from an inactive application.

Statistics should be private by default.

# 17. Database Architecture

Use a local-first database.

Recommended technology:

**SQLite**

It is reliable, lightweight and appropriate for mobile applications.

For Flutter, consider Drift as a type-safe database layer.

Suggested tables:

| Table | Purpose |
|---|---|
| titles | Canonical title information |
| source_entries | Website-specific title records |
| chapters | Chapter metadata |
| library_entries | User library |
| reading_progress | Reading position |
| reading_history | Reading events |
| downloads | Download records |
| images | Cached image metadata |
| adapters | Website compatibility configurations |
| tags | Custom categorization |
| lists | Custom library lists |
| tracker_accounts | External tracker connections |
| sync_queue | Pending synchronization operations |
| statistics | Aggregated activity |

Use foreign keys and appropriate indexes.

Avoid storing large image files directly inside SQLite.

Store images in the application filesystem and maintain their metadata in the database.

# 18. Cloud Synchronization

Cloud synchronization should be optional.

The application should work without an account.

For users who want multi-device synchronization, introduce a cloud service.

Recommended backend:

- Spring Boot.
- PostgreSQL.
- REST APIs.
- WebSockets or push notifications where appropriate.
- Object storage for backup artifacts if necessary.

Since the application is primarily local-first, do not make the backend responsible for rendering or extracting every chapter.

The backend should primarily manage:

- User accounts.
- Library backups.
- Reading progress synchronization.
- Tracker configuration metadata.
- User preferences.
- Device management.
- Notification subscriptions.

## 18.1 Conflict resolution

Consider this situation:

Device A reads chapter 20.

Device B reads chapter 22.

Both devices synchronize.

The system must resolve the conflict.

Recommended approach:

- Last-write-wins for simple preferences.
- Versioned operations for library changes.
- Timestamp and device identifiers.
- Explicit merge rules for reading progress.
- User confirmation for ambiguous destructive changes.

Do not blindly overwrite all records with the latest device snapshot.

# 19. Recommended Technology Stack

The following is the recommended starting stack for this project.

| Layer | Recommended technology |
|---|---|
| Mobile UI | Flutter |
| Application language | Dart |
| Android browser | Android WebView |
| iOS browser | WKWebView |
| Browser integration | flutter_inappwebview |
| DOM analysis | JavaScript |
| Dynamic page observation | MutationObserver |
| Novel extraction | Mozilla Readability + custom parser |
| HTML parsing | DOM APIs |
| Content classification | Rule-based weighted classifier |
| Future ML | LightGBM or scikit-learn model |
| Local database | SQLite + Drift |
| Image cache | Filesystem + metadata database |
| Background jobs | WorkManager / iOS BackgroundTasks |
| Backend | Spring Boot |
| Backend language | Java |
| Server database | PostgreSQL |
| Authentication | OAuth 2.0 / secure token management |
| API communication | REST |
| Notifications | Firebase Cloud Messaging + APNs |
| Testing | Flutter Test, integration tests, Playwright |
| CI/CD | GitHub Actions |

This is a recommended stack, not a claim about Moe Browser's actual implementation.

# 20. Important Improvements Over the Reference Approach

The following improvements would make the application more robust and useful.

## 20.1 Intelligent confidence-based detection

Do not automatically activate reader mode whenever the application finds multiple images.

Instead, calculate confidence using:

- DOM structure.
- Image properties.
- Chapter metadata.
- URL patterns.
- Navigation structure.
- Text content.

If confidence is low, request user confirmation.

Benefit: Fewer incorrect reader-mode activations.

## 20.2 Visual website compatibility debugger

Build an optional developer mode.

It should show:

- Detected content containers.
- Detected images.
- Extracted chapter title.
- Image order.
- Selected navigation links.
- Detection confidence.
- Failed extraction rules.

Allow users to manually select the correct content container.

Benefit: Makes compatibility problems much easier to troubleshoot.

## 20.3 Automatic website learning

When users correct a detection result, the application can store a local compatibility rule.

For example:

A user manually identifies `.chapter-images` as the chapter container.

The application can remember this rule for that domain.

This should be user-controlled and versioned.

Avoid automatically sharing browsing information or custom extraction rules without consent.

## 20.4 Content fingerprinting

Generate a fingerprint for extracted chapters.

Possible inputs:

- Canonical chapter URL.
- Image dimensions.
- Image resource identifiers.
- Stable page metadata.
- Normalized chapter title.

Use hashes to identify duplicates and detect changes.

A fingerprint should not depend entirely on image URLs because some websites use temporary or signed URLs.

## 20.5 Better source migration

The user should not lose their reading progress when switching websites.

For example:

Source A → Source B.

The system should:

1. Identify the canonical title.
2. Match alternative titles.
3. Compare chapter numbers.
4. Map equivalent chapters.
5. Preserve reading history.
6. Ask for confirmation when the mapping is uncertain.

This should be a first-class feature, not an afterthought.

## 20.6 Better offline experience

Improve offline functionality with:

- Automatic preloading of the next chapter.
- Download ranges.
- Per-title storage management.
- Storage usage visualization.
- Failed-download recovery.
- Download prioritization.
- Automatic cleanup policies.

## 20.7 Intelligent reader preferences

Remember reading preferences per media type and optionally per title.

For example:

A user may prefer vertical scrolling for manhwa but paginated reading for manga.

The reader should automatically restore the relevant preference.

## 20.8 Accessibility

Include:

- Screen reader support.
- Text resizing.
- High-contrast themes.
- Keyboard navigation.
- Configurable tap zones.
- Reduced-motion support.
- Dyslexia-friendly fonts as an option.

## 20.9 Privacy-first design

Browsing history and reading history can reveal sensitive interests.

Therefore:

- Keep browsing history local by default.
- Encrypt authentication tokens.
- Protect local backups.
- Allow users to clear website data.
- Provide private browsing.
- Keep cloud synchronization optional.
- Do not collect website content unnecessarily.
- Never expose authentication cookies to adapters or backend services.

# 21. Major Technical Challenges

A universal browser reader is not a trivial scraping application.

The following challenges need to be addressed from the beginning.

| Challenge | Recommended solution |
|---|---|
| Different HTML structures | Generic extraction + adapters |
| Dynamic websites | MutationObserver + navigation monitoring |
| Lazy-loaded images | Controlled scrolling and load observation |
| Incorrect image order | DOM order + explicit page numbering |
| Temporary image URLs | Resolve and validate resource URLs |
| Website redesigns | Adapter versioning and fallback extraction |
| Duplicate manga | Canonical metadata matching |
| Different chapter numbering | Normalized chapter identity |
| Broken websites | Compatibility diagnostics |
| Background limitations | Platform-specific job scheduling |
| High memory usage | Lazy rendering and bounded image caching |
| Website blocking | Respectful request scheduling and supported access |
| Cloud conflicts | Versioned synchronization operations |

# 22. Testing Strategy

Testing should not be limited to checking whether the application opens.

Build a dedicated compatibility test suite.

## 22.1 Test categories

**Browser tests**

- Website loading.
- Redirects.
- Cookies.
- Authentication.
- JavaScript execution.
- Navigation.
- Tab management.

**Detection tests**

- Manga details page.
- Manga chapter page.
- Manhwa chapter page.
- Novel details page.
- Novel chapter page.
- Ordinary article.
- Search results.
- Unknown page.

**Extraction tests**

- Single-image chapter.
- Multiple-image chapter.
- Lazy-loaded images.
- Nested image containers.
- Incorrect image URLs.
- Duplicate images.
- Right-to-left reading order.
- Novel text extraction.

**Reader tests**

- Progress saving.
- Chapter navigation.
- Zoom.
- Scroll restoration.
- Offline reading.
- Theme preferences.

**Synchronization tests**

- Multiple devices.
- Conflicting progress.
- Deleted library entries.
- Offline modifications.
- Reconnection.

Use saved HTML fixtures and synthetic test websites to verify extraction independently of live websites.

Use Playwright for browser automation and regression testing.

# 23. Suggested Development Roadmap

Do not attempt to build every feature simultaneously.

Develop the project in stages.

## Phase 1: Browser foundation

Build:

- Flutter application.
- Embedded browser.
- URL navigation.
- Tab management.
- Basic history.
- JavaScript communication bridge.

Deliverable: A working mobile browser.

## Phase 2: Automatic detection

Build:

- DOM analysis.
- URL analysis.
- Image detection.
- Content classification.
- Confidence scoring.
- Manual reader activation.

Deliverable: The browser can recognize likely manga and novel pages.

## Phase 3: Universal extraction

Build:

- Manga image extraction.
- Image ordering.
- Lazy-loading support.
- Novel extraction.
- Chapter title detection.
- Next/previous chapter detection.

Deliverable: Standardized chapter data from different website structures.

## Phase 4: Reader engine

Build:

- Manga reader.
- Manhwa reader.
- Novel reader.
- Reader settings.
- Progress restoration.
- Image preloading.

Deliverable: A consistent reading experience across supported websites.

## Phase 5: Library

Build:

- Add to library.
- Custom lists.
- Tags.
- Search.
- Sorting.
- Reading statuses.
- Duplicate identification.

Deliverable: A centralized manga and novel library.

## Phase 6: Updates and downloads

Build:

- Chapter update detection.
- Background checking.
- Notifications.
- Download manager.
- Offline reader.
- Storage management.

Deliverable: A complete reading management application.

## Phase 7: Advanced features

Build:

- Website compatibility adapters.
- User-assisted website configuration.
- External tracker integrations.
- Library migration.
- Statistics.
- Cloud synchronization.
- Backup and restore.

Deliverable: A mature alternative to conventional manga reader applications.

# 24. Recommended Internal Module Structure

Keep each component independent.

A suggested project structure:

```text
universal-reader/
│
├── apps/
│   └── mobile/
│       ├── lib/
│       │   ├── browser/
│       │   ├── reader/
│       │   ├── library/
│       │   ├── downloads/
│       │   ├── tracking/
│       │   ├── statistics/
│       │   └── settings/
│       │
│       └── assets/
│
├── browser-engine/
│   ├── navigation/
│   ├── webview-bridge/
│   ├── lifecycle/
│   └── permissions/
│
├── detection-engine/
│   ├── url-analyzer/
│   ├── dom-analyzer/
│   ├── image-analyzer/
│   ├── text-analyzer/
│   └── classifier/
│
├── extraction-engine/
│   ├── manga/
│   ├── manhwa/
│   ├── novel/
│   ├── metadata/
│   └── normalization/
│
├── compatibility-engine/
│   ├── adapters/
│   ├── adapter-manager/
│   ├── configuration/
│   └── diagnostics/
│
├── reader-engine/
│   ├── image-reader/
│   ├── vertical-reader/
│   ├── novel-reader/
│   ├── navigation/
│   └── rendering/
│
├── data/
│   ├── models/
│   ├── repositories/
│   ├── database/
│   └── migrations/
│
├── backend/
│   ├── authentication/
│   ├── library-sync/
│   ├── progress-sync/
│   ├── notifications/
│   └── backups/
│
└── tests/
    ├── detection/
    ├── extraction/
    ├── browser/
    ├── reader/
    └── integration/
```

The folder structure is illustrative. Final boundaries should be determined by actual dependency relationships, not by creating folders for every feature prematurely.

# 25. Final Architectural Recommendation

The most important decision is how to build the universal extraction system.

I recommend a hybrid architecture with the following priority:

1. Generic DOM-based detection.
2. Generic image and text extraction.
3. Confidence-based classification.
4. User-assisted corrections.
5. Optional website adapters.
6. Machine-learning improvements only when supported by real failure data.

Do not begin with hundreds of hardcoded website scrapers.

Do not begin with an expensive AI model that attempts to understand every webpage.

A well-designed rule-based system can solve many common cases efficiently. A modular adapter system can address unusual cases. Machine learning can be introduced later where it provides measurable improvements.

The browser should remain the primary source of website content. The extraction engine should operate on the page that the user has actually opened, preserving the user's legitimate browser session and access permissions.

The application should also work without a cloud account, without a predefined manga catalogue and without requiring the user to configure every website manually.

**The ultimate goal is to build a universal reading layer over the existing web: one browser, one library, one progress system and one consistent reading experience, regardless of which compatible website provides the content.**

### References and technical resources

These are useful starting points for implementing the architecture.

* [Moe Browser official website](https://moebrowser.com/?utm_source=chatgpt.com) — documented product behaviour and features.

* [Moe Browser / MangaPin Google Play listing](https://play.google.com/store/apps/details?id=com.endyq.trackkun&utm_source=chatgpt.com) — product description and release information.

* [Flutter InAppWebView](https://inappwebview.dev/?utm_source=chatgpt.com) — embedded browser implementation.

* [Mozilla Readability](https://github.com/mozilla/readability?utm_source=chatgpt.com) — article and text extraction.

* [MutationObserver documentation](https://developer.mozilla.org/en-US/docs/Web/API/MutationObserver?utm_source=chatgpt.com) — dynamic webpage monitoring.

* [Playwright](https://playwright.dev/?utm_source=chatgpt.com) — browser automation and compatibility testing.

* [Drift](https://drift.simonbinder.eu/?utm_source=chatgpt.com) — SQLite persistence for Flutter.

* [Android WorkManager](https://developer.android.com/develop/background-work/background-tasks/persistent?utm_source=chatgpt.com) — background processing.

* [Apple BackgroundTasks](https://developer.apple.com/documentation/backgroundtasks?utm_source=chatgpt.com) — iOS background processing.

My strongest recommendation: Build the browser, detection engine and extraction engine as separate subsystems. These three components are the foundation of the entire product. The remaining features can evolve independently around them.
