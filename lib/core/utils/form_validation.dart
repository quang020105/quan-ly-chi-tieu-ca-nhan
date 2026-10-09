import '../errors/domain_result.dart';
import '../errors/error_message.dart';

String? validationMessage<T>(DomainResult<T> result) {
  if (result is Failure<T>) return errorMessage(result.code);
  return null;
}
