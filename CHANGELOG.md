# 0.6.1

* Added `embed`, `vecDist`, `hnswParams`, `asyncReference` and `cascadeDelete` to `Field`, and `voiceQueryModel` to `Schema`. These keys are no longer dropped when a schema is read.
* Added `url` and `serviceAccount` to natural language search models.
* `Schema.toString()` and `UpdateSchema.toString()` replace credentials, such as embedding API keys and service account private keys, with `***`. `toMap()` still sends them.
* Added optional parameters: `excludeFields`, `limit` and `offset` on `collections.retrieve()`, `compactStore` on `collection().delete()`, `includeFields` and `excludeFields` on `document().retrieve()`, and `ignoreNotFound` on `document().delete()`.
* Added `operations.getSchemaChanges()`, `operations.clearCache()` and `operations.compactDb()`. `clearCache()` and `compactDb()` return a typed `SuccessStatus`.
* Added `documents.emplace()`.
* Fixed list query params being sent as repeated keys. They are now joined with commas, so `query_by: ['title', 'description']` works.
* `documents.delete()` and `multiSearch.perform()` now accept `Map<String, dynamic>` query params.
* Fixed `UpdateField` equality, which ignored most properties, and `Field` hashing, which put equal fields with `tokenSeparators` or `symbolsToIndex` into a set twice.
* Fixed web builds: the client no longer imports `dart:io`. The runtime deprecation warning that `Synonym` and `Synonyms` wrote to stderr is removed; the `@Deprecated` annotations replace it.
* `collection().delete()` and `collections.retrieve()` have new optional parameters. Code that implements `Collection` or `Collections`, such as a hand-written test fake, must add them. Regenerate mockito mocks with `dart run build_runner build`.
* Deprecated `Collection.overrides`, `override()`, `synonyms` and `synonym()`. Typesense Server v30 removed these endpoints. Use `Client.curationSets` and `Client.synonymSets`.

# 0.6.0

* Added support for Synonym Sets (v30.0+)
* Added support for Curation Sets (v30.0+)
* Added support for Refactored Analytics (v30.0+)
* Added support for Stopwords
* Added support for Conversations & Conversational Models
* Added support for Natural Language Search Models
* Added support for Stemming Dictionaries
* Updated dependencies

# 0.5.2

* Fixed dart analyze issues.
* Updated dependencies.

# 0.5.1

* Added `reference` property in `Field` class.

# 0.5.0

* Added support for nested object fields.
* Updated dependencies.

# 0.4.0

* Requires Dart 3.0 or later.
* Added `Presets` support.
* Updated dependencies.

# 0.3.1

* Added `dimensions` field to support creating a vector field in schema.

# 0.3.0+1

* Update README.

# 0.3.0

* Added support for collection update ([#118](https://github.com/typesense/typesense-dart/issues/118)).
* Updated models ([#120](https://github.com/typesense/typesense-dart/issues/120), [#125](https://github.com/typesense/typesense-dart/issues/125)).
* **Breaking Changes**
  * `Field.type` is an optional field now.

# 0.2.0

* Migrated to null safety.
* **Breaking Changes**
  * `apiKey` in `Configuration` constructor is a required parameter now.
  * `protocol` and `host` in `Node`'s default constructor are required parameters now.

# 0.1.1

* Made changes to support Typsense 0.21 [#89](https://github.com/typesense/typesense-dart/issues/89)
  * New field type `Type.geopoint` added.
  * `exportJSONL` now provides fine-grain control for exporting documents using `queryParams`.

# 0.1.0

* Initial development release.
