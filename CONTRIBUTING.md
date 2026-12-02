# Contribution

Thanks for your interest in contributing! [Feedback][feedback] and [Pull Requests][pr] are most welcome!

Also, you can join our [Slack Community][invite] and say hello 👋️!

[feedback]: https://github.com/typesense/typesense-dart/issues/new/choose
[pr]: https://github.com/typesense/typesense-dart/pulls
[invite]: https://join.slack.com/t/typesense-community/shared_invite/zt-mx4nbsbn-AuOL89O7iBtvkz136egSJg

## Prerequisites

- Dart SDK 3.6.1+
- A running Typesense server for testing (Docker is recommended)

You can override the default testing server connection via the following environment variables:

| Variable             | Default     |
| -------------------- | ----------- |
| `TYPESENSE_HOST`     | `127.0.0.1` |
| `TYPESENSE_PORT`     | `8108`      |
| `TYPESENSE_PROTOCOL` | `http`      |
| `TYPESENSE_API_KEY`  | `xyz`       |

## Getting started

Clone the repository:

```sh
git clone https://github.com/typesense/typesense-dart.git
cd typesense-dart
```

Install dependencies:

```sh
dart pub get
```

## Running tests

Generate test mocks:

```shell
dart run build_runner build
```

Start the local Typesense server (via Docker):

```sh
docker compose up -d
```

Run all tests:

```sh
dart test
```

Stop the Typesense server:

```sh
docker compose down
```

## Keeping up with the API spec

`test/spec_drift_test.dart` checks the client against the Typesense OpenAPI spec in `test/fixtures/openapi.yml`. It needs no server. For every spec operation it checks that the client can call it on the right method and path, and that the call can send every query param. For each request model it checks that every spec key is sent. For each response model it checks that every spec key is read.

Known gaps are listed in `test/fixtures/spec_drift_allowlist.yaml`. The test fails on a gap that is not listed, and on a listed gap that has been fixed.

- **You closed a gap:** delete its entry from the allowlist in the same change.
- **You added a call or a model:** add it to `_calls`, `_writes` or `_reads` in the test, so it is checked too.
- **You are leaving a new gap open on purpose:** add it to the allowlist with a comment saying why.

To move to a newer spec, download it from [typesense-api-spec](https://github.com/typesense/typesense-api-spec):

```sh
curl -fsSL https://raw.githubusercontent.com/typesense/typesense-api-spec/master/openapi.yml -o test/fixtures/openapi.yml
dart test test/spec_drift_test.dart
```

Each failure names the operation or model and the keys that drifted. Implement them, or allowlist the ones you are leaving for later.

## Formatting

```sh
dart format .
```

## Static analysis

```sh
dart analyze
```

## Before submitting

Please ensure:

- All tests pass
- Code is formatted `dart format .`
- `dart analyze` reports no issues
- New features include tests

Thank you!
