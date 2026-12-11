import 'package:autoequal/autoequal.dart';
import 'package:equatable/equatable.dart';

abstract class Base extends Equatable {
  const Base(this.path, this.id);

  final String path;
  final int id;
}

@autoequal
class Sub extends Base {
  const Sub(super.path, super.id);

  @ignore
  @override
  String get path => super.path;

  @override
  List<Object?> get props => _$props;
}
