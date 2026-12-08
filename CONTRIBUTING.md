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

`test/spec_drift/` checks the client against the Typesense OpenAPI spec in `test/fixtures/openapi.yml`, without a server. It checks the method, path and query params of every operation, every key of every request body, and every key each response model reads.

Known gaps are listed in `test/spec_drift/allowlist.yaml`. The test fails on a gap that is not listed, and on a listed gap that has been fixed. Each failure says what to fix, and which allowlist entry to add if you leave it open.

- **You closed a gap:** delete its allowlist entry in the same change.
- **You added an endpoint:** add its call to `calls` in `test/spec_drift/registry.dart`, and a `Read` for its response model to `reads`, or the operation to `untypedResponses` if it returns a plain `Map`. The entries for similar endpoints show the pattern.
- **You are leaving a gap open:** add it to the allowlist with a comment saying why.

Only `[]` lookups count as reads. A model that copies a nested object with `Map.from(...)` before parsing it needs a separate `Read` for that object.

To move to a newer spec:

```sh
dart run tool/update_spec.dart   # latest master, or pass a commit, branch or tag
dart test test/spec_drift
```

This also regenerates the `Op` and `SpecSchema` enums, so a registry entry for a dropped or renamed operation becomes a compile error. In the PR, link `https://github.com/typesense/typesense-api-spec/compare/<old>...<new>` so reviewers can read the upstream changes instead of the YAML diff.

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
