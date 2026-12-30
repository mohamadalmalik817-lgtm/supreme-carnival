import 'package:flutter_test/flutter_test.dart';
import 'package:center_inventory/main.dart';
void main(){
 test('Arabic numerals are normalized',(){
   expect(normalizeDigits(' ١٢٣٫٥ '),'123.5');
   expect(normalizeDigits('۱۲۳'),'123');
 });
 test('configuration validates the Supabase host and public key',(){
   expect(validEndpoint('https://example.supabase.co'),isTrue);
   expect(validEndpoint('http://example.supabase.co'),isFalse);
   expect(validEndpoint('https://example.supabase.co.evil.com'),isFalse);
   expect(validPublicKey('sb_publishable_example'),isTrue);
   expect(validPublicKey('sb_secret_example'),isFalse);
 });
}
