# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

### Documentation

* README: Coldwheel Pro is available, with a link to the plans and the demo.

## [0.3.0] - 2026-12-27

### Features

* Base module `frach/serverless-pypi-index/aws` 0.6.0, with its fixes: index pages load in big buckets, a percent-encoded project name no longer skips private packages, an empty password no longer lets a user in, and the edge function can no longer read package files.
* Index policy: `policy_s3_bucket`, `policy_s3_key` and `policy_cache_ttl` point the index at a file with blocked versions, cooldown exemptions and an allowlist. The `policy_writer_policy_json` output is the IAM policy for whatever writes the file.
* `upload_concurrency` limits how many uploads run at the same time.

## [0.2.0] - 2026-11-26

### Features

* Base module `frach/serverless-pypi-index/aws` 0.4.0: uploads with `twine upload`, `uv publish` and `poetry publish`. New inputs `upload_enabled` (off by default) and `upload_credentials`, new outputs `upload_url`, `upload_secret_arn` and `upload_secret_name`. Upload credentials are separate from the read credentials and existing files are never overwritten.

### Changes

* `make e2e`: deploys the wrapper to a sandbox account and runs the base module's end-to-end suite against it.
* `make parity` (also in CI): fails when an input or output of the pinned base module isn't passed through unchanged.

## [0.1.0] - 2026-11-23

### Features

* First version: wraps `frach/serverless-pypi-index/aws` 0.3.0 with Basic Auth, the pypi.org fallback and a 7-day upstream cooldown on by default.

[Unreleased]: https://github.com/coldwheel-dev/terraform-aws-pypi/compare/v0.3.0...HEAD
[0.3.0]: https://github.com/coldwheel-dev/terraform-aws-pypi/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/coldwheel-dev/terraform-aws-pypi/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/coldwheel-dev/terraform-aws-pypi/releases/tag/v0.1.0
