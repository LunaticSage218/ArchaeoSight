import 'package:logto_dart_sdk/logto_dart_sdk.dart';
import 'package:http/http.dart' as http;

final logto = LogtoClient(
  config: const LogtoConfig(
    appId: 'eq9gh40l7paqkmlfvy1x0',
    endpoint: 'https://ng3ggf.logto.app/',
  ),
  httpClient: http.Client(),
);
