import 'package:test/test.dart';
import 'package:typesense/typesense.dart';

class _CurationSet implements CurationSetSchema {
  @override
  final String name = 'offers';
  @override
  final String description = 'Sale';
  @override
  final List<CurationObjectSchema> items = [];
}

void main() {
  test('reads metadata through the public set interfaces', () {
    final CurationSetSchema curation = _CurationSet();
    final SynonymSetCreateSchema synonym =
        SynonymSetSchema(name: 'shoes', items: []);
    expect(curation.description, 'Sale');
    expect(synonym.name, 'shoes');
  });

  test('curation upserts only send a description when supplied', () {
    final request = CurationSetUpsertSchema(items: [], description: 'Sale');
    expect(request.description, 'Sale');
    expect(request.toJson(), {'items': [], 'description': 'Sale'});
    expect(CurationSetUpsertSchema(items: []).toJson(), {'items': []});
  });

  test('single and listed curation sets read optional descriptions', () {
    for (final description in ['Sale', null]) {
      final json = {
        'name': 'offers',
        'items': [],
        if (description != null) 'description': description,
      };
      expect(CurationSetSchema.fromJson(json).description, description);
      expect(
          CurationSetsListEntrySchema.fromJson(json).description, description);
    }
  });

  test('synonym set names are read from responses and omitted on upsert', () {
    for (final name in ['shoes', null]) {
      final json = {'items': [], if (name != null) 'name': name};
      final upserted = SynonymSetCreateSchema.fromJson(json);
      expect(upserted.name, name);
      expect(upserted.toJson(), {'items': []});
      expect(SynonymSetRetrieveSchema.fromJson(json).name, name);
    }
  });
}
