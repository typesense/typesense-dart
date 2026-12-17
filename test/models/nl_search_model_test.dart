import 'package:test/test.dart';

import 'package:typesense/src/models/models.dart';

void main() {
  group('NLSearchModelCreateSchema', () {
    test('sends url and service_account', () {
      final schema = NLSearchModelCreateSchema(
        modelName: 'google/gemini-2.5-flash',
        projectId: 'my-project',
        url: 'https://example.openai.azure.com',
        serviceAccount: GcpServiceAccount(
          clientEmail: 'svc@my-project.iam.gserviceaccount.com',
          privateKey: 'key',
        ),
      );

      expect(schema.toJson(), {
        'model_name': 'google/gemini-2.5-flash',
        'project_id': 'my-project',
        'url': 'https://example.openai.azure.com',
        'service_account': {
          'client_email': 'svc@my-project.iam.gserviceaccount.com',
          'private_key': 'key',
        },
      });
    });
  });

  group('NLSearchModelSchema', () {
    test('reads url and service_account', () {
      final schema = NLSearchModelSchema.fromJson({
        'id': 'gemini',
        'model_name': 'google/gemini-2.5-flash',
        'url': 'https://example.openai.azure.com',
        'service_account': {
          'client_email': 'svc@my-project.iam.gserviceaccount.com',
          'private_key': 'key',
          'token_uri': 'https://oauth2.googleapis.com/token',
        },
      });

      expect(schema.url, 'https://example.openai.azure.com');
      expect(schema.serviceAccount!.clientEmail,
          'svc@my-project.iam.gserviceaccount.com');
      expect(schema.serviceAccount!.tokenUri,
          'https://oauth2.googleapis.com/token');
    });
  });
}
