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

`test/spec_drift/` checks the client against the Typesense OpenAPI spec in `test/fixtures/openapi.yml`. It needs no server. For every spec operation it checks that the client can call it on the right method and path, and that the call can send every query param. It checks that the request body the client sends has every key of the spec's request schema, and nothing else. For each response model it checks that every spec key is read.

Known gaps are listed in `test/spec_drift/allowlist.yaml`. The test fails on a gap that is not listed, and on a listed gap that has been fixed.

- **You closed a gap:** delete its entry from the allowlist in the same change.
- **You added an endpoint:** add its call to `calls` in `test/spec_drift/registry.dart`. If the client parses the response into a model, add the model to `reads`; if it returns a plain `Map`, add the operation to `untypedResponses`. The test tells you when one is missing.
- **You are leaving a new gap open on purpose:** add it to the allowlist with a comment saying why.

The first line of the spec names the [typesense-api-spec](https://github.com/typesense/typesense-api-spec) commit it came from. To move to a newer spec, run:

```sh
dart run tool/update_spec.dart   # latest master, or pass a commit, branch or tag
dart test test/spec_drift
```

In the PR, link the upstream changes, `https://github.com/typesense/typesense-api-spec/compare/<old>...<new>`, so reviewers can read them in place of the YAML diff.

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
