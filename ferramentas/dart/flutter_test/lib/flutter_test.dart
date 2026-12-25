import 'dart:io';
import 'package:matcher/matcher.dart';
export 'package:matcher/matcher.dart';
void expect(dynamic a, dynamic m, {String? reason, dynamic skip}) {
  final w = wrapMatcher(m); final st = {};
  if (!w.matches(a, st)) { final d = StringDescription(); w.describe(d); throw 'esperado: $d\nveio: $a ${reason ?? ''}'; }
}
void test(String n, dynamic Function() f){ try{ f(); print('ok  $n'); }catch(e,s){ print('FALHOU $n\n$e\n${s.toString().split("\n").where((l)=>l.contains("_test.dart:")||l.contains("motor_editor_app")).take(4).join("\n")}'); exitCode=1; } }
void group(String n, dynamic Function() f)=>f();
