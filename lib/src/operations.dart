import 'models/models.dart';
import 'services/api_call.dart';

class Operations {
  final ApiCall _apiCall;
  static const String resourcepath = '/operations';

  const Operations(ApiCall apiCall) : _apiCall = apiCall;

  /// Creates a point-in-time snapshot of a Typesense node's state and data at
  /// the specified [snapshotPath].
  ///
  /// A backup of the specified snapshot directory can be created and then later
  /// restored, if needed, as a data directory.
  Future<Map<String, dynamic>> createSnapshot(String snapshotPath) async {
    return await _apiCall.post('$resourcepath/snapshot',
        queryParams: {'snapshot_path': snapshotPath});
  }

  /// Triggers a follower node to initiate the raft voting process, which
  /// triggers leader re-election.
  ///
  /// The follower node against which this operation is run will become the new
  /// leader, once this command succeeds.
  Future<Map<String, dynamic>> initLeaderElection() async {
    return await _apiCall.post('$resourcepath/vote');
  }

  /// Returns the progress of each collection schema change still running.
  ///
  /// The list is empty when no schema change is in progress.
  Future<List<SchemaChangeStatus>> getSchemaChanges() async {
    final response = await _apiCall.getList('$resourcepath/schema_changes');
    return response
        .map((item) =>
            SchemaChangeStatus.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  /// Clears the cached responses of search requests sent with `use_cache`.
  Future<SuccessStatus> clearCache() async {
    return SuccessStatus.fromJson(
        await _apiCall.post('$resourcepath/cache/clear'));
  }

  /// Compacts the on-disk database.
  ///
  /// This can reduce disk use and read latency after many writes. It does not
  /// block the database, but is best run off-peak.
  Future<SuccessStatus> compactDb() async {
    return SuccessStatus.fromJson(
        await _apiCall.post('$resourcepath/db/compact'));
  }

  /// Start logging the requests which take more than [threshold] duration to
  /// complete.
  ///
  /// Slow requests are logged to the primary log file, with the prefix `SLOW
  /// REQUEST`.
  Future<Map<String, dynamic>> toggleSlowRequestLog(Duration threshold) async {
    return await _apiCall.post('/config', bodyParameters: {
      'log-slow-requests-time-ms': threshold.inMilliseconds
    });
  }
}
