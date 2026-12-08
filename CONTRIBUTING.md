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

`test/spec_drift/` checks the client against the Typesense OpenAPI spec in `test/fixtures/openapi.yml`. It needs no server. For every spec operation it checks that the client can call it on the right method and path, and that the call can send every query param. It checks that the request body the client sends has every key of the spec's request schema, and nothing else. For each response model it checks that every spec key is read, and that every object a response can be has a model that reads it. Where the spec gives a `oneOf`, each option is checked.

Known gaps are listed in `test/spec_drift/allowlist.yaml`. The test fails on a gap that is not listed, and on a listed gap that has been fixed.

- **You closed a gap:** delete its entry from the allowlist in the same change.
- **You added an endpoint:** add its call to `calls` in `test/spec_drift/registry.dart`. If the client parses the response into a model, add a `Read` for it to `reads`; if it returns a plain `Map`, add the operation to `untypedResponses`. The test tells you when one is missing, and gives the line to add.
- **You are leaving a new gap open on purpose:** add it to the allowlist with a comment saying why.

The registry refers to spec operations and schemas through the `Op` and `SpecSchema` enums, which `tool/update_spec.dart` generates from the spec, so your editor completes them.

An entry in `calls` maps an operation to the client call that reaches it. The call gets the client `c`, a sample value for every query param the spec lists `q`, and a sample request body `b`, and passes on as much of them as the client method takes:

```dart
Op.createNLSearchModel: (c, q, b) =>
    c.nlSearchModels.create(NLSearchModelCreateSchema.fromJson(b)),
Op.retrieveStopwordsSet: (c, q, b) => c.stopword('setId').retrieve(),
Op.retrieveAnalyticsRules: (c, q, b) =>
    c.analytics.rules().retrieve(ruleTag: q['rule_tag'] as String?),
```

Path params are checked against their own name as the sample value (`setId` for `{setId}`), or `1` for an integer. If a request model has no `fromJson`, build it from `b` with a small helper next to `calls`, like `_stopwordCreate`.

When the request body is a `oneOf`, the call runs once with a sample of each option, so it must send each shape with the client method for it. `createAnalyticsRule` takes one rule or a list of them:

```dart
Op.createAnalyticsRule: (c, q, b) => b is List
    ? c.analytics.rules().createMany([
        for (final rule in b) AnalyticsRuleCreateSchema.fromJson(rule),
      ])
    : c.analytics.rules().create(AnalyticsRuleCreateSchema.fromJson(b)),
```

An entry in `reads` pairs a response model's parser with the spec response it parses: a named schema, or the inline response of an operation:

```dart
Read(StopwordSchema.fromJson, schema: SpecSchema.StopwordsSetSchema),
Read(StopwordDeleteSchema.fromJson, response: Op.deleteStopwordsSet),
Read(AnalyticsRuleParams.fromJson,
    schema: SpecSchema.AnalyticsRuleCreate, at: 'params'),
```

Only `[]` lookups count as reads. If a model copies a nested object with `Map<String, dynamic>.from(...)` before parsing it, the test cannot see what is read from the copy, so give the model that parses the copy its own `Read`. Use `at:` when the nested object has no schema name of its own. In an `at:` path, `oneOf[1]` picks the second option of a `oneOf`, and `[]` alone the items of an array, as in `oneOf[1][].oneOf[1]`.

The first line of the spec names the [typesense-api-spec](https://github.com/typesense/typesense-api-spec) commit it came from. To move to a newer spec, run the following. It also regenerates the enums, so a registry entry for an operation or schema the spec dropped or renamed becomes a compile error in `registry.dart`. To regenerate only the enums from the vendored spec, without downloading, pass `--regenerate`.

```sh
dart run tool/update_spec.dart   # latest master, or pass a commit, branch or tag
dart test test/spec_drift
```

In the PR, link the upstream changes, `https://github.com/typesense/typesense-api-spec/compare/<old>...<new>`, so reviewers can read them in place of the YAML diff.

Each failure names the operation or model and the keys that drifted, says what closes the gap, and gives the allowlist entry to use if you are leaving it for later.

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
