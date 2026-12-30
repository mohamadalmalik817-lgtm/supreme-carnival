import 'dart:io' show Platform;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const gold = Color(0xffD5AB53);
const defaultEndpoint = String.fromEnvironment('SUPABASE_URL');
const defaultPublicKey = String.fromEnvironment('SUPABASE_KEY');
SupabaseClient get db => Supabase.instance.client;
String normalizeDigits(String input) {
  const arabic='٠١٢٣٤٥٦٧٨٩'; const persian='۰۱۲۳۴۵۶۷۸۹';
  var output=input.trim();
  for(var i=0;i<10;i++){output=output.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');}
  return output.replaceAll('٫','.');
}
String money(num value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 2);
bool validPublicKey(String key){
  if(key.startsWith('sb_publishable_'))return true;
  try{
    final pieces=key.split('.');
    if(pieces.length!=3)return false;
    final payload=jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(pieces[1]))));
    return payload is Map && payload['role']=='anon';
  }catch(_){return false;}
}
bool validEndpoint(String url){
  final uri=Uri.tryParse(url);
  return uri!=null&&uri.scheme=='https'&&uri.host.endsWith('.supabase.co')&&uri.userInfo.isEmpty&&uri.path.isEmpty&&uri.query.isEmpty;
}
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs=await SharedPreferences.getInstance();
  final endpoint=prefs.getString('endpoint')??defaultEndpoint;
  final key=prefs.getString('publicKey')??defaultPublicKey;
  bool ready=false;
  if(validEndpoint(endpoint)&&validPublicKey(key)){
    try{await Supabase.initialize(url:endpoint,anonKey:key);ready=true;}catch(_){}
  }
  runApp(InventoryApp(prefs:prefs,ready:ready));
}
class InventoryApp extends StatefulWidget {
  const InventoryApp({super.key,required this.prefs,required this.ready});
  final SharedPreferences prefs;
  final bool ready;
  @override State<InventoryApp> createState()=>_InventoryAppState();
}
class _InventoryAppState extends State<InventoryApp> {
  late bool ready=widget.ready;
  Future<void> setup(String endpoint,String key) async{
    await Supabase.initialize(url:endpoint,anonKey:key);
    await widget.prefs.setString('endpoint',endpoint);
    await widget.prefs.setString('publicKey',key);
    if(mounted)setState(()=>ready=true);
  }
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'جرد السنتر الصيني', debugShowCheckedModeBanner: false,
    locale: const Locale('ar'), supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(useMaterial3: true, brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark),
      scaffoldBackgroundColor: const Color(0xff141414),
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder())),
    home: !ready ? SetupScreen(onSetup:setup)
      : StreamBuilder<AuthState>(stream: db.auth.onAuthStateChange, builder: (_, snapshot) =>
          db.auth.currentSession == null ? const Login() : Warehouse(key:ValueKey(db.auth.currentUser?.id))),
  );
}
class SetupScreen extends StatefulWidget{
  const SetupScreen({super.key,required this.onSetup});
  final Future<void> Function(String,String) onSetup;
  @override State<SetupScreen> createState()=>_SetupScreenState();
}
class _SetupScreenState extends State<SetupScreen>{
  final address=TextEditingController(),key=TextEditingController();
  bool busy=false;String? error;
  @override void dispose(){address.dispose();key.dispose();super.dispose();}
  Future<void> connect() async{
    final url=address.text.trim().replaceFirst(RegExp(r'/+$'),'');
    final token=key.text.trim();
    if(!validEndpoint(url)||!validPublicKey(token)){
      setState(()=>error='أدخل رابط مشروع Supabase ومفتاحه العام فقط.');return;
    }
    setState((){busy=true;error=null;});
    try{await widget.onSetup(url,token);}catch(_){if(mounted)setState(()=>error='تعذر إعداد الاتصال.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(body:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:450),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Icon(Icons.inventory_2_outlined,color:gold,size:64),
      const SizedBox(height:20),Text('شركة السنتر الصيني',style:Theme.of(context).textTheme.headlineMedium?.copyWith(color:gold)),
      const SizedBox(height:8),const Text('ربط قاعدة بيانات المستودع (مرة واحدة لكل جهاز)'),
      const SizedBox(height:24),TextField(controller:address,keyboardType:TextInputType.url,textDirection:TextDirection.ltr,decoration:const InputDecoration(labelText:'رابط مشروع Supabase')),
      const SizedBox(height:12),TextField(controller:key,textDirection:TextDirection.ltr,decoration:const InputDecoration(labelText:'المفتاح العام Publishable أو anon')),
      if(error!=null) Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:const TextStyle(color:Colors.orangeAccent))),
      const SizedBox(height:16),FilledButton(onPressed:busy?null:connect,child:Text(busy?'جارٍ الإعداد…':'ربط قاعدة البيانات'))
    ])))));
}
class Login extends StatefulWidget {
  const Login({super.key});
  @override State<Login> createState() => _LoginState();
}
class _LoginState extends State<Login> {
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false; String? error;
  @override void dispose() { email.dispose(); password.dispose(); super.dispose(); }
  Future<void> login() async {
    setState(() {busy=true; error=null;});
    try { await db.auth.signInWithPassword(email: email.text.trim(), password: password.text); }
    catch (_) { if(mounted) setState(()=>error='تعذر تسجيل الدخول. تحقق من الحساب والاتصال.'); }
    finally { if(mounted) setState(()=>busy=false); }
  }
  @override Widget build(BuildContext context) => Scaffold(body: Center(child: SingleChildScrollView(
    padding: const EdgeInsets.all(24), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.inventory_2_outlined, color: gold, size: 64),
      const SizedBox(height: 20),
      Text('شركة السنتر الصيني', style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: gold)),
      const Text('إدارة وجرد المستودع'), const SizedBox(height: 28),
      TextField(controller:email, keyboardType:TextInputType.emailAddress, decoration:const InputDecoration(labelText:'البريد الإلكتروني')),
      const SizedBox(height: 12),
      TextField(controller:password, obscureText:true, decoration:const InputDecoration(labelText:'كلمة المرور'), onSubmitted:(_)=>busy?null:login()),
      if(error!=null) Padding(padding:const EdgeInsets.all(12),child:Text(error!,style:const TextStyle(color:Colors.orangeAccent))),
      const SizedBox(height: 18),
      SizedBox(width: double.infinity, child: FilledButton(onPressed:busy?null:login, child:Text(busy?'جارٍ تسجيل الدخول…':'دخول')))
    ])))));
}
class Warehouse extends StatefulWidget {
  const Warehouse({super.key});
  @override State<Warehouse> createState()=>_WarehouseState();
}
class _WarehouseState extends State<Warehouse> {
  late final Stream<List<Map<String,dynamic>>> products;
  late final Stream<List<Map<String,dynamic>>> movements;
  late final Future<Map<String,dynamic>?> profile;
  String search=''; int page=0; bool lowOnly=false;
  final query=TextEditingController();
  @override void dispose(){query.dispose();super.dispose();}
  @override void initState(){
    super.initState();
    products=db.from('products').stream(primaryKey:['id']).order('name');
    movements=db.from('movements').stream(primaryKey:['id']).order('id',ascending:false).limit(100);
    profile=db.from('staff').select().eq('user_id',db.auth.currentUser!.id).maybeSingle();
  }
  void message(String text){ if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text))); }
  Future<void> edit([Map<String,dynamic>? item]) async {
    await showDialog(context:context,builder:(_)=>ProductEditor(item:item));
  }
  Future<void> move(Map<String,dynamic> item) async {
    await showDialog(context:context,builder:(_)=>MovementEditor(item:item));
  }
  Future<void> recount(Map<String,dynamic> item) async {
    await showDialog(context:context,builder:(_)=>CountEditor(item:item));
  }
  Future<void> scan() async {
    final value=await Navigator.push<String>(context,MaterialPageRoute(builder:(_)=>const ScanPage()));
    if(value!=null&&mounted){query.text=value;setState(()=>search=value);}
  }
  Future<void> export(List<Map<String,dynamic>> items) async {
    String cell(Object? value) {
      var raw=(value??'').toString();
      if(value is String && RegExp(r'^\s*[=+@-]').hasMatch(raw)){raw="'$raw";}
      return '"${raw.replaceAll('"','""')}"';
    }
    final rows=<String>['اسم الصنف,باركود,القسم,الوحدة,الكمية,سعر الشراء,سعر البيع,قيمة المخزون'];
    for(final p in items){
      rows.add([p['name'],p['barcode'],p['category'],p['unit'],p['quantity'],p['cost'],p['price'],(p['quantity'] as num)*(p['cost'] as num)].map(cell).join(','));
    }
    await Clipboard.setData(ClipboardData(text:rows.join('\r\n')));
    message('تم نسخ تقرير الجرد بصيغة CSV');
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('جرد السنتر الصيني',style:TextStyle(color:gold,fontWeight:FontWeight.bold)),
      actions:[IconButton(tooltip:'تسجيل الخروج',onPressed:()=>db.auth.signOut(),icon:const Icon(Icons.logout))]),
    bottomNavigationBar:NavigationBar(selectedIndex:page,onDestinationSelected:(i)=>setState(()=>page=i),destinations:const [
      NavigationDestination(icon:Icon(Icons.dashboard_outlined),label:'الجرد'),
      NavigationDestination(icon:Icon(Icons.swap_vert),label:'الحركات')]),
    floatingActionButton:page==0?FloatingActionButton.extended(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('صنف جديد')):null,
    body:FutureBuilder<Map<String,dynamic>?>(future:profile,builder:(context,p){
      if(p.connectionState==ConnectionState.waiting) return const Center(child:CircularProgressIndicator());
      if(p.hasError||p.data==null||p.data!['active']!=true) return const Center(child:Text('هذا الحساب غير مفعّل في المستودع'));
      return StreamBuilder<List<Map<String,dynamic>>>(stream:products,builder:(context,s){
        if(s.hasError) return const Center(child:Text('تعذر الاتصال بالمخزون'));
        if(!s.hasData) return const Center(child:CircularProgressIndicator());
        final all=s.data!;
        if(page==1) return StreamBuilder<List<Map<String,dynamic>>>(stream:movements,builder:(context,m){
          if(m.hasError) return const Center(child:Text('تعذر تحميل سجل الحركات'));
          if(!m.hasData) return const Center(child:CircularProgressIndicator());
          if(m.data!.isEmpty) return const Center(child:Text('لا توجد حركات مسجلة'));
          final names={for(final item in all)item['id']:item['name']};
          return ListView.builder(itemCount:m.data!.length,itemBuilder:(_,i){
            final row=m.data![i], delta=row['delta'] as int;
            final local=DateTime.tryParse(row['created_at'].toString())?.toLocal();
            return ListTile(leading:Icon(delta>0?Icons.call_received:Icons.call_made,color:delta>0?Colors.greenAccent:Colors.orangeAccent),
              title:Text(names[row['product_id']]?.toString()??'صنف'),
              subtitle:Text('${row['actor_name']} • ${local?.toString().split('.').first??''}\n${row['note']}'),
              trailing:Text('${delta>0?'+':''}$delta'));
          });
        });
        final low=all.where((x)=>x['quantity']<=x['minimum']).length;
        final value=all.fold<num>(0,(sum,x)=>sum+(x['quantity'] as num)*(x['cost'] as num));
        final matches=all.where((x)=>(!lowOnly||x['quantity']<=x['minimum'])&&
          '${x['name']} ${x['barcode']??''} ${x['category']}'.toLowerCase().contains(search.toLowerCase())).toList();
        return ListView(padding:const EdgeInsets.fromLTRB(16,12,16,100),children:[
          Text('مرحباً ${p.data!['name']}',style:Theme.of(context).textTheme.titleMedium),
          const SizedBox(height:12),
          Wrap(spacing:10,runSpacing:10,children:[
            stat('الأصناف','${all.length}',Icons.inventory_2),
            stat('نقص المخزون','$low',Icons.warning_amber),
            stat('قيمة المخزون (ل.س)',money(value),Icons.payments_outlined)]),
          const SizedBox(height:18),
          TextField(controller:query,onChanged:(x)=>setState(()=>search=x),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:'بحث بالاسم أو الباركود أو القسم',suffixIcon:Platform.isAndroid?IconButton(tooltip:'مسح الباركود بالكاميرا',onPressed:scan,icon:const Icon(Icons.qr_code_scanner)):null)),
          Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:()=>export(all),icon:const Icon(Icons.content_copy),label:const Text('نسخ تقرير الجرد'))),
          FilterChip(label:const Text('المخزون المنخفض فقط'),selected:lowOnly,onSelected:(v)=>setState(()=>lowOnly=v)),
          if(matches.isEmpty) const Center(child:Padding(padding:EdgeInsets.all(32),child:Text('لا توجد أصناف مطابقة'))),
          for(final item in matches) Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[Expanded(child:Text(item['name'],style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold))),
              Text('${item['quantity']} ${item['unit']}',style:TextStyle(color:item['quantity']<=item['minimum']?Colors.orangeAccent:gold,fontSize:17))]),
            Text('${item['category']} • باركود: ${item['barcode']??'—'}'),
            Text('الشراء: ${money(item['cost'])} | البيع: ${money(item['price'])} ل.س'),
            Wrap(spacing:8,children:[
              OutlinedButton.icon(onPressed:()=>edit(item),icon:const Icon(Icons.edit_outlined),label:const Text('تعديل')),
              FilledButton.icon(onPressed:()=>move(item),icon:const Icon(Icons.swap_vert),label:const Text('وارد / صادر')),
              OutlinedButton.icon(onPressed:()=>recount(item),icon:const Icon(Icons.fact_check_outlined),label:const Text('جرد فعلي'))])
          ])))
        ]);
      });
    }));
  Widget stat(String title,String value,IconData icon)=>Container(width:165,padding:const EdgeInsets.all(14),
    decoration:BoxDecoration(color:const Color(0xff242424),borderRadius:BorderRadius.circular(16),border:Border.all(color:const Color(0xff4d4129))),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(icon,color:gold),const SizedBox(height:8),Text(value,style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold)),Text(title)]));
}
class ProductEditor extends StatefulWidget {
  const ProductEditor({super.key,this.item});
  final Map<String,dynamic>? item;
  @override State<ProductEditor> createState()=>_ProductEditorState();
}
class _ProductEditorState extends State<ProductEditor> {
  late final Map<String,TextEditingController> fields;
  bool busy=false; String? error;
  final labels={'name':'اسم الصنف','barcode':'الباركود','category':'القسم','unit':'وحدة القياس','minimum':'حد التنبيه','cost':'سعر الشراء (ل.س)','price':'سعر البيع (ل.س)'};
  @override void initState(){super.initState();fields={for(final k in labels.keys) k:TextEditingController(text:widget.item?[k]?.toString()??(k=='unit'?'قطعة': ['minimum','cost','price'].contains(k)?'0':''))};}
  @override void dispose(){for(final c in fields.values){c.dispose();} super.dispose();}
  Future<void> save() async {
    final name=fields['name']!.text.trim(), unit=fields['unit']!.text.trim(), barcode=fields['barcode']!.text.trim();
    final minimum=int.tryParse(normalizeDigits(fields['minimum']!.text)),cost=num.tryParse(normalizeDigits(fields['cost']!.text)),price=num.tryParse(normalizeDigits(fields['price']!.text));
    if(name.isEmpty||unit.isEmpty||minimum==null||minimum<0||cost==null||cost<0||!cost.isFinite||price==null||price<0||!price.isFinite){setState(()=>error='تأكد من الاسم والوحدة والأسعار والكميات');return;}
    setState((){busy=true;error=null;});
    try {
      final data={'name':name,'unit':unit,'barcode':barcode.isEmpty?null:barcode,'category':fields['category']!.text.trim(),'minimum':minimum,'cost':cost,'price':price};
      if(widget.item==null) {await db.from('products').insert(data);} else {await db.from('products').update(data).eq('id',widget.item!['id']);}
      if(mounted) Navigator.pop(context);
    } catch(_){if(mounted)setState(()=>error='لم يتم الحفظ. تحقق من الاتصال وعدم تكرار الباركود.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>AlertDialog(title:Text(widget.item==null?'إضافة صنف':'تعديل صنف'),content:SizedBox(width:420,child:SingleChildScrollView(child:Column(children:[
    for(final e in labels.entries) Padding(padding:const EdgeInsets.only(bottom:10),child:TextField(controller:fields[e.key],keyboardType:['minimum','cost','price'].contains(e.key)?const TextInputType.numberWithOptions(decimal:true):TextInputType.text,decoration:InputDecoration(labelText:e.value))),
    if(error!=null) Text(error!,style:const TextStyle(color:Colors.orangeAccent))
  ]))),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(context),child:const Text('إلغاء')),FilledButton(onPressed:busy?null:save,child:Text(busy?'جارٍ الحفظ…':'حفظ'))]);
}
class MovementEditor extends StatefulWidget {
  const MovementEditor({super.key,required this.item});
  final Map<String,dynamic> item;
  @override State<MovementEditor> createState()=>_MovementEditorState();
}
class _MovementEditorState extends State<MovementEditor> {
  final qty=TextEditingController(),note=TextEditingController();
  bool incoming=true,busy=false; String? error;
  @override void dispose(){qty.dispose();note.dispose();super.dispose();}
  Future<void> save() async {
    final n=int.tryParse(normalizeDigits(qty.text));
    if(n==null||n<=0){setState(()=>error='أدخل كمية صحيحة أكبر من صفر');return;}
    setState((){busy=true;error=null;});
    try{await db.rpc('apply_movement',params:{'p_product':widget.item['id'],'p_delta':incoming?n:-n,'p_note':note.text.trim()});if(mounted)Navigator.pop(context);}
    catch(_){if(mounted)setState(()=>error='تعذر الحفظ. تحقق من الكمية المتاحة والاتصال.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>AlertDialog(title:Text(widget.item['name']),content:Column(mainAxisSize:MainAxisSize.min,children:[
    SegmentedButton<bool>(segments:const [ButtonSegment(value:true,label:Text('وارد')),ButtonSegment(value:false,label:Text('صادر'))],selected:{incoming},onSelectionChanged:busy?null:(s)=>setState(()=>incoming=s.first)),
    const SizedBox(height:12),
    TextField(controller:qty,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'الكمية')),
    const SizedBox(height:12),TextField(controller:note,decoration:const InputDecoration(labelText:'ملاحظة')),
    if(error!=null) Text(error!,style:const TextStyle(color:Colors.orangeAccent))
  ]),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(context),child:const Text('إلغاء')),FilledButton(onPressed:busy?null:save,child:Text(busy?'جارٍ التسجيل…':'تأكيد الحركة'))]);
}

class CountEditor extends StatefulWidget {
  const CountEditor({super.key,required this.item});
  final Map<String,dynamic> item;
  @override State<CountEditor> createState()=>_CountEditorState();
}
class _CountEditorState extends State<CountEditor> {
  final count=TextEditingController(),reason=TextEditingController();
  bool busy=false; String? error;
  @override void dispose(){count.dispose();reason.dispose();super.dispose();}
  Future<void> save() async {
    final actual=int.tryParse(normalizeDigits(count.text));
    if(actual==null||actual<0||reason.text.trim().isEmpty){setState(()=>error='أدخل الكمية الفعلية وملاحظة الجرد');return;}
    setState((){busy=true;error=null;});
    try{
      await db.rpc('recount_product',params:{'p_product':widget.item['id'],'p_expected':widget.item['quantity'],'p_actual':actual,'p_note':reason.text.trim()});
      if(mounted)Navigator.pop(context);
    }catch(_){if(mounted)setState(()=>error='تعذر الجرد. ربما تغير الرصيد من جهاز آخر؛ أغلق النافذة وأعد المحاولة.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>AlertDialog(
    title:Text('جرد فعلي: ${widget.item['name']}'),
    content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      Text('الرصيد المسجل: ${widget.item['quantity']} ${widget.item['unit']}'),
      const SizedBox(height:12),TextField(controller:count,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'الكمية الفعلية')),
      const SizedBox(height:12),TextField(controller:reason,decoration:const InputDecoration(labelText:'سبب التصحيح / ملاحظة')),
      if(error!=null) Text(error!,style:const TextStyle(color:Colors.orangeAccent))
    ])),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(context),child:const Text('إلغاء')),FilledButton(onPressed:busy?null:save,child:Text(busy?'جارٍ الحفظ…':'اعتماد الجرد'))]);
}
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override State<ScanPage> createState()=>_ScanPageState();
}
class _ScanPageState extends State<ScanPage>{
  bool detected=false;
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('مسح الباركود')),
    body:MobileScanner(onDetect:(capture){
      if(detected)return;
      for(final code in capture.barcodes){
        final value=code.rawValue;
        if(value!=null&&value.isNotEmpty){detected=true;Navigator.pop(context,value);return;}
      }
    }));
}
