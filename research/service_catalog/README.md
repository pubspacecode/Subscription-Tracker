# Subscription Service Catalog Research

Verified: 24 October 2026

This is the review dataset and source material for the bundled offline app catalog. It is research material; do not treat every candidate as independently verified or currently offered in every market.

## Summary

- 78 unique services
- 20 country markets
- 65 records backed strongly enough to mark `active_verified`
- 13 records marked `active_needs_final_qa`
- 60 high-confidence and 18 medium-confidence records
- 15 service categories
- 0 guessed prices
- 1 merchant statement descriptor retained because the provider documents it
- 78 locally stored service-brand images with source provenance and checksums
- 42 provider-site images at reviewable resolution
- 27 provider-site images below 128px that should be replaced before production
- 9 provider App Store icons used when the service website exposed no usable icon

The additional launch markets beyond the original request are New Zealand, Japan, South Korea, and the United Arab Emirates. They were selected as practical launch candidates because they have established paid digital-service ecosystems and locally billed subscription products. This is a product-scope decision rather than a claim about the value or development status of countries not included.

## Expanded recurring-payment research

The provider catalog is now accompanied by a broader recurring-payment model researched on 25 October 2026:

- `CATEGORY_RESEARCH.md` explains the competitor findings, category gaps, and recommended app model.
- `category_taxonomy.csv` defines 68 categories across subscriptions, bills, contracts, government obligations, debt, contributions, and periodic renewals.
- `market_category_profiles.csv` records priority recurring-payment categories for all 20 target markets.
- `competitor_benchmark.csv` compares the official recurring-payment scope of Orbit, Rocket Money, PocketGuard, Copilot Money, YNAB, Bobby, and Hiatus.
- `recurring_provider_candidates.csv` adds 477 country-category rows covering 313 telecom, utility, insurance, transport, home and membership provider names across all 20 supported markets.
- `recurring_templates.csv` keeps 22 fragmented or sensitive obligations—such as rent, tax, loans, school fees and local services—out of the branded provider catalog.
- `PROVIDER_RESEARCH.md` records the provider-directory methodology, market counts, QA rules and launch recommendation.
- The mobile app's offline search catalog is generated into `assets/catalog/` by `export_runtime_catalog.mjs`; it contains global service entries and one compact country JSON file per supported market.
- The app catalog also includes a comparison pass against user-provided Orbit screenshots. It adds common digital and lifestyle services beyond the regional recurring-bill candidates.
- `import_orbit_screenshot_logos.mjs` crops the provider marks shown in those screenshots into `assets/catalog/brand-logos/orbit_*.png`; the bundled picker and saved subscription rows use these assets when available.
- Orbit-reference additions are discovery candidates, not proof of current availability, plan names, or regional eligibility. Review them before release. Logo crops are trademarks taken from supplied screenshots and require distribution-rights review; use provider-authorized artwork when appropriate.

These files do not add unverified provider brands to `services.csv`. They define what the next provider-research pass should cover and which recurring commitments should use generic user-entered templates instead of a branded catalog.

## Files

- `services.csv` is the canonical review dataset.
- `recurring_provider_candidates.csv` is the non-digital provider expansion and remains a review dataset until rows pass final QA.
- `recurring_templates.csv` contains provider-independent recurring-payment templates.
- `assets/catalog/` is the app-bundled offline catalog, generated from `recurring_provider_candidates.csv` plus global services.
- `logos/` contains normalized 256px PNG review assets keyed by `service_id`.
- `logo_contact_sheet.png` provides a visual review of every collected image.
- This report provides a visual market view and the QA queue.

Multi-value CSV cells use `|`. Country codes are ISO 3166-1 alpha-2. Currencies use ISO 4217 codes.

## Logo collection and rights review

Every service record now includes `logo_local_path`, `logo_source_url`, collection status, source dimensions, MIME type, SHA-256 checksum, rights status, and review notes.

- Provider-site icons were preferred because the provider exposes them directly.
- When a website did not expose a usable raster icon, the provider's current Apple App Store listing supplied the review image.
- Images are normalized onto a transparent 256 by 256 canvas without changing the underlying artwork.
- `collected_low_resolution` means the original source is below 128px on at least one side. These images are acceptable for identifying candidates but should be replaced before production bundling.
- `collected_app_store_review_required` identifies an App Store fallback that requires final product and rights review.
- All records remain `trademark_review_required`. Collection does not establish permission to redistribute trademarks in the released application.
- The visual contact sheet should be reviewed for current branding, regional redirects, generic parent-company marks, and insufficient contrast in dark mode.

## Coverage by market

| Market | Code | Count | Regional examples |
|---|---:|---:|---|
| India | IN | 31 | JioHotstar; SonyLIV; ZEE5; Sun NXT; aha; hoichoi; JioSaavn Pro; The Hindu; Swiggy One; Tata Play Binge |
| United States | US | 17 | Hulu; Peacock; HBO Max; Paramount+ |
| United Kingdom | GB | 16 | NOW; ITVX Premium; The Irish Times |
| Ireland | IE | 15 | NOW; The Irish Times |
| Germany | DE | 18 | RTL+; Joyn+; WOW; waipu.tv; BookBeat |
| France | FR | 16 | CANAL+; Molotov; HBO Max |
| Spain | ES | 16 | Movistar Plus+; Filmin; HBO Max |
| Italy | IT | 14 | Infinity+ |
| Netherlands | NL | 16 | Videoland; NLZIET; HBO Max |
| Sweden | SE | 17 | BookBeat; Storytel; TV4 Play Plus |
| Norway | NO | 16 | Storytel; Viaplay; HBO Max |
| Denmark | DK | 15 | Allente; HBO Max |
| Finland | FI | 16 | Ruutu+; MTV Katsomo+; HBO Max |
| Canada | CA | 15 | Crave; Paramount+ |
| Australia | AU | 19 | Stan; BINGE; Kayo Sports; Foxtel Now |
| New Zealand | NZ | 15 | Neon; Sky Sport Now |
| Singapore | SG | 20 | Singtel CAST; Viu Premium; WeTV VIP; iQIYI; KKBOX; The Straits Times |
| Japan | JP | 16 | U-NEXT; Hulu Japan; ABEMA Premium |
| South Korea | KR | 14 | Coupang WOW; TVING |
| United Arab Emirates | AE | 16 | OSN+; STARZPLAY; Shahid VIP |

Counts include broadly available global services as well as regional services. They measure catalog coverage and should not be interpreted as market size.

## Coverage by category

| Category | Count |
|---|---:|
| Video streaming | 47 |
| News | 5 |
| Live TV | 4 |
| Music streaming | 4 |
| Audiobooks | 2 |
| Cloud storage | 2 |
| Delivery membership | 2 |
| Fitness | 2 |
| Sports streaming | 2 |
| Video bundle | 2 |
| Creative software | 1 |
| Finance news | 1 |
| Gaming | 1 |
| Membership bundle | 1 |
| Productivity | 1 |
| Shopping membership | 1 |

The first research pass intentionally emphasizes frequently recurring consumer subscriptions and regional streaming services. A second pass should deepen non-entertainment categories such as software, password managers, education, telecom, cloud hosting, and professional publications.

## India review list

The India catalog currently contains:

- Global: Netflix; YouTube Premium; Google One; Amazon Prime Video; Microsoft 365; Spotify Premium; Apple Music; Apple TV; iCloud+; Apple Arcade; Crunchyroll; Adobe Creative Cloud.
- Video and OTT: JioHotstar; SonyLIV; ZEE5; Sun NXT; aha; hoichoi; discovery+ India; Tata Play Binge; Airtel Xstream Play.
- Music: JioSaavn Pro.
- News and finance: The Hindu Digital; The Indian Express; ET Prime; Moneycontrol PRO.
- Memberships: Times Prime; Swiggy One; Zomato Gold.
- Fitness: cultpass; HealthifyMe.

## Final QA queue

These records are useful candidates but should be manually checked in the provider's localized checkout before being bundled. Dynamic or account-specific sites were not treated as conclusive evidence for every detail.

| Service | Markets | Status | Review reason |
|---|---|---|---|
| Microsoft 365 | All target markets | Active verified | Confirm localized checkout currencies. |
| Crunchyroll | Most target markets | Active verified | Confirm any additional or removed country availability; South Korea is deliberately omitted. |
| TVING | KR | Active verified | Korean-language review of current base-plan cadence. |
| RTL+ | DE | Active verified | Dynamic plan page. |
| waipu.tv | DE | Active verified | Dynamic package details. |
| JioHotstar | IN | Needs final QA | Dynamic plan page and recent brand transition. |
| Sun NXT | IN | Needs final QA | Dynamic subscription details. |
| hoichoi | IN | Needs final QA | Confirm current plan cadence. |
| JioSaavn Pro | IN | Needs final QA | Dynamic checkout. |
| ET Prime | IN | Needs final QA | Confirm current plan cadence. |
| Moneycontrol PRO | IN | Needs final QA | Dynamic promotional offers. |
| Times Prime | IN | Needs final QA | Frequently changing partner benefits. |
| Swiggy One | IN | Needs final QA | Account and city-dependent availability. |
| Zomato Gold | IN | Needs final QA | Details primarily exposed inside the app. |
| cultpass | IN | Needs final QA | City and facility-dependent plans. |
| HealthifyMe | IN | Needs final QA | Personalized checkout plans. |
| Airtel Xstream Play | IN | Needs final QA | Telecom bundle variations. |
| discovery+ India | IN | Needs final QA | Dynamic plan details. |

## Merchant aliases and privacy

Merchant aliases are not brand-name guesses. A bank statement descriptor can differ by payment processor, App Store billing, reseller, telecom partner, country, or card network.

For that reason:

- Alias fields are empty unless a provider-owned billing page documents the descriptor.
- `BINGE - Premium Monthly` is the one documented example in this pass.
- Search keywords are for catalog discovery and must not automatically be treated as bank aliases.
- Future aliases should come from provider documentation or privacy-safe and explicitly user-confirmed statement examples.
- Imported statements and transaction descriptions should continue to remain on-device.

## Data-model guidance

The CSV is deliberately compatible with a future JSON/Hive catalog, but it should be normalized before production use:

1. Keep a stable `service_id` that never changes with branding.
2. Store localized display names and search keywords separately when translations are added.
3. Move countries into a service-region relation rather than duplicating service records.
4. Store prices in a separate dated offers table; prices are volatile and intentionally absent here.
5. Keep merchant aliases in a separately reviewed dataset with provenance per alias.
6. Preserve `verified_date`, `source_urls`, and `confidence` in the publishing workflow.
7. Keep regional entities separate when billing and ownership differ. `hulu` and `hulu_japan` are intentionally distinct.

## Research method

- Preferred provider-owned product, help, terms, and localized subscription pages.
- Used provider-owned marketplaces only when they clearly documented recurring third-party offers.
- Recorded billing periods only when the source explicitly supported them.
- Recorded currencies as locale metadata rather than as price claims.
- Excluded candidates whose current paid offering could not be verified strongly enough.
- Did not infer transaction aliases from brand names.

The full source list is stored per service in `services.csv`. Representative official references include:

- Netflix availability: https://help.netflix.com/en/node/14164
- YouTube paid-membership availability: https://support.google.com/youtube/answer/6307365?hl=en-GB
- Google One availability: https://support.google.com/googleone/answer/9080668?hl=en-GB
- Spotify availability: https://support.spotify.com/gd/article/where-spotify-is-available/
- Apple Media Services availability: https://support.apple.com/en-au/118205
- Disney+ availability: https://help.disneyplus.com/in/article/disneyplus-location-availability
- HBO Max availability: https://help.max.com/sr-en/Answer/Detail/000002518
- SonyLIV India plans: https://www.sonyliv.com/subscription
- ZEE5 subscription help: https://helpcenter.zee5.com/portal/en/kb/articles/how-do-i-purchase-a-premium-subscription
- aha FAQ: https://www.aha.video/faq.html

## Known limitations

- This is a curated launch catalog rather than an exhaustive list of every paid service.
- Provider availability and billing terms can change after the verification date.
- Some official pages are dynamic or account gated.
- Currency does not imply a fixed price.
- Generic products sold through telecom or app-store bundles may create different statement descriptors.
- Europe is represented through selected launch markets rather than every European country.
- Trademark and logo licensing were not evaluated in this research pass.

Before application bundling, rerun the final QA queue, validate all URLs automatically, review category naming, and convert approved records into a versioned catalog schema.
