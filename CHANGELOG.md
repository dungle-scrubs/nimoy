# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.6](https://github.com/dungle-scrubs/nimoy/compare/v0.1.5...v0.1.6) (2026-06-29)


### Added

* Nimoy 0.1.5 ([e907944](https://github.com/dungle-scrubs/nimoy/commit/e9079446b6819fd05d48d10924ed37e36461d10b))

## [0.1.5](https://github.com/dungle-scrubs/nimoy/releases/tag/v0.1.5) - 2026-06-29

### Added
- Calculator-notebook with natural-language arithmetic, variables, units,
  currency and crypto conversion, and inline results.
- Optional AI generation and autocomplete (local MLX/Ollama or cloud Groq).

### Security
- API keys stored in the macOS Keychain.
- Rate caches isolated on `@MainActor`.
