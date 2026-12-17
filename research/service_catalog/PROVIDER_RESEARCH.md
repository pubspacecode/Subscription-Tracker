# Recurring Provider Directory

Verified: 25 October 2026

This is a curated first-release discovery directory, not an exhaustive registry of every local utility, insurer, school, municipality, or merchant. It extends the existing digital-subscription catalog into telecom, utilities, insurance, transport, housing-adjacent and membership billers while keeping generic obligations separate.

## Summary

- 477 provider-country-category candidate rows
- 313 distinct provider display names
- 20 supported markets
- 24 covered named-provider categories
- 202 rows directly supported by the cited current regulator, public directory, or market source
- 275 rows retained in the final-QA queue
- 22 generic recurring templates for fragmented or sensitive payees
- No prices or bank-statement aliases guessed
- Logo collection is deliberately pending for these new candidates; every row carries trademark review status

## Market coverage

| Code | Market | Candidate rows | Distinct brands | Categories |
|---|---|---:|---:|---:|
| IN | India | 42 | 34 | 11 |
| US | United States | 30 | 19 | 15 |
| GB | United Kingdom | 32 | 21 | 11 |
| IE | Ireland | 22 | 14 | 9 |
| DE | Germany | 20 | 12 | 8 |
| FR | France | 22 | 13 | 10 |
| ES | Spain | 25 | 14 | 11 |
| IT | Italy | 24 | 13 | 10 |
| NL | Netherlands | 23 | 14 | 10 |
| SE | Sweden | 17 | 12 | 8 |
| NO | Norway | 17 | 12 | 9 |
| DK | Denmark | 19 | 13 | 11 |
| FI | Finland | 19 | 12 | 9 |
| CA | Canada | 29 | 17 | 11 |
| AU | Australia | 25 | 17 | 10 |
| NZ | New Zealand | 26 | 16 | 11 |
| SG | Singapore | 23 | 16 | 9 |
| JP | Japan | 21 | 16 | 9 |
| KR | South Korea | 18 | 14 | 8 |
| AE | United Arab Emirates | 23 | 14 | 10 |

## Inclusion rules

1. Prefer providers named by a current regulator, government directory, public billing network, or official market participant list.
2. Add well-established national or major-regional providers as active_needs_final_qa when the market source did not name them directly.
3. Keep one row per provider, market, and category so search relevance and category filtering remain explicit.
4. Keep rent, loans, taxes, school fees, childcare, local services, permits, court payments and similar obligations as generic templates.
5. Do not infer merchant aliases from brand names. Statement descriptors require provider documentation or privacy-safe user-confirmed evidence.
6. Treat logos as a separate rights-reviewed asset workflow. logo_pending_collection is not a production-ready logo.

## Product recommendation

Bundle only rows promoted to active_verified after final QA. Ship the remaining rows behind a review flag or exclude them from the first catalog release. Search should rank the user's country first, then globally recognized services, and always allow a custom entry when no provider matches.
