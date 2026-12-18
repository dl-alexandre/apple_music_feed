# Changelog

## 0.4.0 (Unreleased)

### Added
- Implement Apple Media Feed export discovery, paginated part listing, and streamed downloads to disk.
- Add `:feed_base_url` with the documented `https://api.media.apple.com` default while retaining the legacy catalog `:base_url`.
- Add bounded HTTPS-only redirects for expiring `exportLocation` URLs without forwarding authorization headers.

### Changed
- Keep the former catalog functions and configuration available as deprecated compatibility calls; personalized recommendations now use `/v1/me/recommendations` and the `music-user-token` header.
- Document the migration to `apple_music_api` for online catalog requests.

## 0.3.1 (2026-12-18)

### Security

- Raise the minimum Req, JOSE, Mint and HPAX versions to exclude releases with known advisories.

### Packaging

- Include the changelog and MIT license in the Hex package.

## 0.3.0 (2026-06-10)

### Changed
- Narrowed token-generation `rescue` to expected error types so programmer errors propagate.

### Fixed
- README installation snippet updated to `~> 0.2.0`.

## 0.2.0 (2026-06-09)

- Coordinated version bump across all packages; added missing documentation

## 0.1.0 (2025-04-13)

- Initial release
- Apple Music feed and chart discovery client
- JWT token generation and token caching
