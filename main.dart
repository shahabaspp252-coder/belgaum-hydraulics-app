import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';

const yellow = Color(0xFFFFC629);
const ink = Color(0xFF202124);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Db.instance.init();
  runApp(const BelgaumApp());
}

class BelgaumApp extends StatelessWidget {
  const BelgaumApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'BELGAUM HYDRAULICS',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: yellow),
      scaffoldBackgroundColor: const Color(0xFFF7F7F5),
      appBarTheme: const AppBarTheme(backgroundColor: yellow, foregroundColor: ink),
      useMaterial3: true,
    ),
    home: const HomePage(),
  );
}

class Db {
  Db._();
  static final instance = Db._();
  Database? database;

  Future<void> init() async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dir = await getApplicationDocumentsDirectory();
    database = await openDatabase(p.join(dir.path, 'belgaum_hydraulics.db'),
      version: 1,
      onCreate: (d, v) async {
        await d.execute('CREATE TABLE customers(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT, machine TEXT, address TEXT)');
        await d.execute('CREATE TABLE tools(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, category TEXT, quantity REAL DEFAULT 0, buy_rate REAL DEFAULT 0, sell_rate REAL DEFAULT 0)');
        await d.execute('CREATE TABLE entries(id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, title TEXT NOT NULL, party TEXT, amount REAL NOT NULL, method TEXT, note TEXT, created_at TEXT NOT NULL)');
        await d.execute('CREATE TABLE jobs(id INTEGER PRIMARY KEY AUTOINCREMENT, customer TEXT NOT NULL, machine TEXT, complaint TEXT, status TEXT NOT NULL, total REAL DEFAULT 0, paid REAL DEFAULT 0, created_at TEXT NOT NULL)');
      });
  }

  Future<List<Map<String,Object?>>> all(String table) => database!.query(table, orderBy: 'id DESC');
  Future<int> add(String table, Map<String,Object?> data) => database!.insert(table, data);
  Future<int> remove(String table, int id) => database!.delete(table, where: 'id=?', whereArgs: [id]);
  Future<double> sum(String kind) async {
    final r = await database!.rawQuery('SELECT COALESCE(SUM(amount),0) AS total FROM entries WHERE kind=?', [kind]);
    return (r.first['total'] as num).toDouble();
  }
  Future<double> pending() async {
    final r = await database!.rawQuery('SELECT COALESCE(SUM(total-paid),0) AS total FROM jobs');
    return (r.first['total'] as num).toDouble();
  }
  Future<String> backup() async {
    final dir = await getApplicationDocumentsDirectory();
    final src = p.join(dir.path, 'belgaum_hydraulics.db');
    final destDir = await getDownloadsDirectory() ?? dir;
    final dest = p.join(destDir.path, 'belgaum_backup_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.db');
    await File(src).copy(dest);
    return dest;
  }
}

typedef Tr = String Function(String,String,String);

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  int tab = 0, revision = 0;
  String language = 'English', role = 'Owner';
  void refresh() => setState(() => revision++);
  String tr(String en, String ml, String hi) => language == 'മലയാളം' ? ml : language == 'हिन्दी' ? hi : en;

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardPage(key: ValueKey('d$revision'), tr: tr),
      CustomersPage(key: ValueKey('c$revision'), tr: tr, changed: refresh),
      ToolsPage(key: ValueKey('t$revision'), tr: tr, changed: refresh),
      AccountsPage(key: ValueKey('a$revision'), tr: tr),
      JobsPage(key: ValueKey('j$revision'), tr: tr, changed: refresh),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('BELGAUM HYDRAULICS', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          PopupMenuButton<String>(icon: const Icon(Icons.language), onSelected: (v)=>setState(()=>language=v),
            itemBuilder: (_)=>const [PopupMenuItem(value:'English',child:Text('English')),PopupMenuItem(value:'മലയാളം',child:Text('മലയാളം')),PopupMenuItem(value:'हिन्दी',child:Text('हिन्दी'))]),
          PopupMenuButton<String>(icon: const Icon(Icons.account_circle_outlined), onSelected: (v)=>setState(()=>role=v),
            itemBuilder: (_)=>const [PopupMenuItem(value:'Owner',child:Text('Owner')),PopupMenuItem(value:'Staff',child:Text('Staff')),PopupMenuItem(value:'Customer',child:Text('Customer'))]),
        ]),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:[
        NavigationDestination(icon:const Icon(Icons.dashboard_outlined),label:tr('Home','ഹോം','होम')),
        NavigationDestination(icon:const Icon(Icons.people_outline),label:tr('Customers','കസ്റ്റമർ','ग्राहक')),
        NavigationDestination(icon:const Icon(Icons.handyman_outlined),label:tr('Tools','ടൂളുകൾ','औज़ार')),
        NavigationDestination(icon:const Icon(Icons.account_balance_wallet_outlined),label:tr('Accounts','കണക്ക്','हिसाब')),
        NavigationDestination(icon:const Icon(Icons.build_circle_outlined),label:tr('Jobs','ജോലികൾ','काम')),
      ]),
      floatingActionButton: tab==3 ? FloatingActionButton.extended(backgroundColor:yellow,foregroundColor:ink,onPressed:()=>entryDialog(context,refresh,tr),icon:const Icon(Icons.add),label:Text(tr('Add entry','എൻട്രി ചേർക്കുക','एंट्री जोड़ें'))) : null,
    );
  }
}

class DashboardPage extends StatelessWidget {
  final Tr tr; const DashboardPage({super.key,required this.tr});
  @override Widget build(BuildContext context)=>FutureBuilder<List<double>>(
    future:Future.wait([Db.instance.sum('income'),Db.instance.sum('expense'),Db.instance.pending()]),
    builder:(c,s){
      final income=s.data?[0]??0,expense=s.data?[1]??0,pending=s.data?[2]??0;
      return ListView(padding:const EdgeInsets.all(16),children:[
        Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:yellow,borderRadius:BorderRadius.circular(18)),child:const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('BELGAUM HYDRAULICS',style:TextStyle(fontSize:22,fontWeight:FontWeight.w900,color:ink)),
          Text('Workshop Management System',style:TextStyle(color:ink)),SizedBox(height:12),
          Text('Customers • Tools • Payments • Jobs',style:TextStyle(fontWeight:FontWeight.w600,color:ink))
        ])),
        const SizedBox(height:14),
        Wrap(spacing:10,runSpacing:10,children:[
          metric(context,tr('Income','വരവ്','आय'),income,Colors.green),
          metric(context,tr('Expenses','ചെലവ്','खर्च'),expense,Colors.red),
          metric(context,tr('Pending','ബാക്കി','बाकी'),pending,Colors.orange),
          metric(context,tr('Net','ശേഷിപ്പ്','शेष'),income-expense,Colors.blue),
        ]),
        Card(child:ListTile(leading:const Icon(Icons.picture_as_pdf,color:Colors.red),title:Text(tr('PDF receipts','PDF രസീതുകൾ','PDF रसीदें')),subtitle:Text(tr('Open payment receipts','പേയ്‌മെന്റ് രസീതുകൾ കാണുക','भुगतान रसीदें देखें')),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ReceiptPicker(tr:tr))))),
        Card(child:ListTile(leading:const Icon(Icons.backup),title:Text(tr('Backup database','ഡാറ്റ ബാക്കപ്പ്','डेटा बैकअप')),subtitle:Text(tr('Copy local database to Downloads','ഡാറ്റാബേസ് Downloads-ലേക്ക് പകർത്തുക','डेटाबेस Downloads में कॉपी करें')),onTap:()async{try{final path=await Db.instance.backup();if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Backup saved: $path')));}catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Backup failed: $e')));}})),
      ]);
    });
  Widget metric(BuildContext c,String label,double amount,Color color)=>SizedBox(width:(MediaQuery.of(c).size.width-42)/2,child:Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(Icons.currency_rupee,color:color),Text(label),Text('₹${amount.toStringAsFixed(2)}',style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold))]))));
}

class CustomersPage extends StatefulWidget { final Tr tr;final VoidCallback changed;const CustomersPage({super.key,required this.tr,required this.changed});@override State<CustomersPage> createState()=>_CustomersPageState();}
class _CustomersPageState extends State<CustomersPage>{
 String query='';
 @override Widget build(BuildContext c)=>Scaffold(body:Column(children:[
  Padding(padding:const EdgeInsets.all(12),child:TextField(decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:widget.tr('Search customer','കസ്റ്റമറെ തിരയുക','ग्राहक खोजें'),border:OutlineInputBorder(borderRadius:BorderRadius.circular(12))),onChanged:(v)=>setState(()=>query=v))),
  Expanded(child:FutureBuilder<List<Map<String,Object?>>>(future:Db.instance.all('customers'),builder:(c,s){final rows=(s.data??[]).where((r)=>'${r['name']} ${r['phone']}'.toLowerCase().contains(query.toLowerCase())).toList();return ListView(children:rows.map((r)=>Card(child:ListTile(leading:const CircleAvatar(backgroundColor:yellow,child:Icon(Icons.person,color:ink)),title:Text('${r['name']}'),subtitle:Text('${r['phone']??''} • ${r['machine']??''}'),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()async{await Db.instance.remove('customers',r['id'] as int);widget.changed();})))) .toList();})),
 ]),floatingActionButton:FloatingActionButton(backgroundColor:yellow,foregroundColor:ink,onPressed:()=>customerDialog(c,widget.changed,widget.tr),child:const Icon(Icons.add)));
}

class ToolsPage extends StatelessWidget {final Tr tr;final VoidCallback changed;const ToolsPage({super.key,required this.tr,required this.changed});@override Widget build(BuildContext c)=>Scaffold(body:FutureBuilder<List<Map<String,Object?>>>(future:Db.instance.all('tools'),builder:(c,s)=>ListView(padding:const EdgeInsets.all(12),children:[
 ...(s.data??[]).map((r)=>Card(child:ListTile(leading:const Icon(Icons.handyman,color:Color(0xFFB17B00)),title:Text('${r['name']}'),subtitle:Text('Qty ${r['quantity']} • Buy ₹${r['buy_rate']} • Rate ₹${r['sell_rate']}'),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()async{await Db.instance.remove('tools',r['id'] as int);changed();})))),
 if((s.data??[]).isEmpty)const Padding(padding:EdgeInsets.all(30),child:Text('No tools added yet',textAlign:TextAlign.center))
 ])),floatingActionButton:FloatingActionButton(backgroundColor:yellow,foregroundColor:ink,onPressed:()=>toolDialog(c,changed,tr),child:const Icon(Icons.add)));
}

class AccountsPage extends StatelessWidget {final Tr tr;const AccountsPage({super.key,required this.tr});@override Widget build(BuildContext c)=>FutureBuilder<List<Map<String,Object?>>>(future:Db.instance.all('entries'),builder:(c,s)=>ListView(padding:const EdgeInsets.all(12),children:[
 ...(s.data??[]).map((r){final inc=r['kind']=='income';return Card(child:ListTile(leading:Icon(inc?Icons.south_west:Icons.north_east,color:inc?Colors.green:Colors.red),title:Text('${r['title']}'),subtitle:Text('${r['party']??''} • ${r['created_at']} • ${r['method']??''}'),trailing:Text('${inc?'+':'-'}₹${r['amount']}',style:TextStyle(fontWeight:FontWeight.bold,color:inc?Colors.green:Colors.red)),onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>ReceiptPage(entry:r)))));}),
 if((s.data??[]).isEmpty)const Padding(padding:EdgeInsets.all(30),child:Text('No account entries yet',textAlign:TextAlign.center))
 ]));}

class JobsPage extends StatelessWidget {final Tr tr;final VoidCallback changed;const JobsPage({super.key,required this.tr,required this.changed});@override Widget build(BuildContext c)=>Scaffold(body:FutureBuilder<List<Map<String,Object?>>>(future:Db.instance.all('jobs'),builder:(c,s)=>ListView(padding:const EdgeInsets.all(12),children:[
 ...(s.data??[]).map((r)=>Card(child:ListTile(leading:const Icon(Icons.build,color:Color(0xFFB17B00)),title:Text('${r['customer']}'),subtitle:Text('${r['machine']??''} • ${r['status']} • Bill ₹${r['total']} / Paid ₹${r['paid']}'),trailing:Text('Due ₹${((r['total'] as num)-(r['paid'] as num)).toStringAsFixed(0)}')))),
 if((s.data??[]).isEmpty)const Padding(padding:EdgeInsets.all(30),child:Text('No jobs added yet',textAlign:TextAlign.center))
 ])),floatingActionButton:FloatingActionButton(backgroundColor:yellow,foregroundColor:ink,onPressed:()=>jobDialog(c,changed,tr),child:const Icon(Icons.add)));}

Widget input(TextEditingController ctl,String label,{bool number=false})=>Padding(padding:const EdgeInsets.only(bottom:9),child:TextField(controller:ctl,keyboardType:number?const TextInputType.numberWithOptions(decimal:true):TextInputType.text,decoration:InputDecoration(labelText:label,border:const OutlineInputBorder())));
Future<void> customerDialog(BuildContext c,VoidCallback done,Tr tr)async{
 final n=TextEditingController(),p1=TextEditingController(),m=TextEditingController(),a=TextEditingController();
 await showDialog(context:c,builder:(_)=>AlertDialog(title:Text(tr('Add customer','കസ്റ്റമറെ ചേർക്കുക','ग्राहक जोड़ें')),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[input(n,'Customer name'),input(p1,'Phone'),input(m,'JCB / Vehicle number'),input(a,'Address')])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()async{if(n.text.trim().isEmpty)return;await Db.instance.add('customers',{'name':n.text,'phone':p1.text,'machine':m.text,'address':a.text});if(c.mounted)Navigator.pop(c);done();},child:const Text('Save'))]));
}
Future<void> toolDialog(BuildContext c,VoidCallback done,Tr tr)async{
 final n=TextEditingController(),cat=TextEditingController(),q=TextEditingController(text:'1'),b=TextEditingController(text:'0'),s=TextEditingController(text:'0');
 await showDialog(context:c,builder:(_)=>AlertDialog(title:Text(tr('Add tool / part','ടൂൾ / പാർട്ട് ചേർക്കുക','औज़ार / पार्ट जोड़ें')),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[input(n,'Name'),input(cat,'Category'),input(q,'Quantity',number:true),input(b,'Purchase rate',number:true),input(s,'Selling rate',number:true)])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()async{if(n.text.trim().isEmpty)return;await Db.instance.add('tools',{'name':n.text,'category':cat.text,'quantity':double.tryParse(q.text)??0,'buy_rate':double.tryParse(b.text)??0,'sell_rate':double.tryParse(s.text)??0});if(c.mounted)Navigator.pop(c);done();},child:const Text('Save'))]));
}
Future<void> jobDialog(BuildContext c,VoidCallback done,Tr tr)async{
 final n=TextEditingController(),m=TextEditingController(),work=TextEditingController(),total=TextEditingController(text:'0'),paid=TextEditingController(text:'0');String status='Pending';
 await showDialog(context:c,builder:(_)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(title:Text(tr('New job card','പുതിയ ജോബ് കാർഡ്','नया जॉब कार्ड')),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[input(n,'Customer name'),input(m,'JCB number / model'),input(work,'Work details'),input(total,'Total bill',number:true),input(paid,'Paid amount',number:true),DropdownButtonFormField<String>(value:status,items:['Pending','In progress','Completed','Delivered'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>set(()=>status=v??'Pending'))])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()async{if(n.text.trim().isEmpty)return;await Db.instance.add('jobs',{'customer':n.text,'machine':m.text,'complaint':work.text,'status':status,'total':double.tryParse(total.text)??0,'paid':double.tryParse(paid.text)??0,'created_at':DateTime.now().toIso8601String()});if(c.mounted)Navigator.pop(c);done();},child:const Text('Save'))]})));
}
Future<void> entryDialog(BuildContext c,VoidCallback done,Tr tr)async{
 final title=TextEditingController(),party=TextEditingController(),amount=TextEditingController(),method=TextEditingController(text:'Cash'),note=TextEditingController();String kind='income';
 await showDialog(context:c,builder:(_)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(title:Text(tr('Add income / expense','വരവ് / ചെലവ് ചേർക്കുക','आय / खर्च जोड़ें')),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButtonFormField<String>(value:kind,items:const [DropdownMenuItem(value:'income',child:Text('Income / Payment received')),DropdownMenuItem(value:'expense',child:Text('Expense / Payment given'))],onChanged:(v)=>set(()=>kind=v??'income')),input(title,'Description'),input(party,'Customer / Supplier'),input(amount,'Amount',number:true),input(method,'Method: Cash / UPI / Bank'),input(note,'Note')])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()async{final v=double.tryParse(amount.text);if(title.text.trim().isEmpty||v==null||v<=0)return;await Db.instance.add('entries',{'kind':kind,'title':title.text,'party':party.text,'amount':v,'method':method.text,'note':note.text,'created_at':DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())});if(c.mounted)Navigator.pop(c);done();},child:const Text('Save'))]})));
}

class ReceiptPicker extends StatelessWidget {final Tr tr;const ReceiptPicker({super.key,required this.tr});@override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:Text(tr('Choose receipt','രസീത് തിരഞ്ഞെടുക്കുക','रसीद चुनें'))),body:FutureBuilder<List<Map<String,Object?>>>(future:Db.instance.all('entries'),builder:(c,s)=>ListView(children:(s.data??[]).where((r)=>r['kind']=='income').map((r)=>ListTile(title:Text('${r['title']}'),subtitle:Text('${r['party']} • ₹${r['amount']}'),trailing:const Icon(Icons.picture_as_pdf),onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>ReceiptPage(entry:r))))).toList())));}
class ReceiptPage extends StatelessWidget {
 final Map<String,Object?> entry;const ReceiptPage({super.key,required this.entry});
 Future<Uint8List> pdfBytes()async{
  final doc=pw.Document();
  doc.addPage(pw.Page(pageFormat:PdfPageFormat.a4,build:(_)=>pw.Container(padding:const pw.EdgeInsets.all(28),child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
   pw.Container(color:PdfColor.fromHex('#FFC629'),padding:const pw.EdgeInsets.all(18),width:double.infinity,child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[pw.Text('BELGAUM HYDRAULICS',style:pw.TextStyle(fontSize:22,fontWeight:pw.FontWeight.bold)),pw.Text('WORKSHOP PAYMENT RECEIPT')]),
   pw.SizedBox(height:25),pw.Text('Receipt No: RCP-${entry['id']}'),pw.Text('Date: ${entry['created_at']}'),pw.SizedBox(height:18),pw.Text('Received from: ${entry['party']??'Customer'}'),pw.Text('For: ${entry['title']}'),pw.Text('Payment method: ${entry['method']??'Cash'}'),pw.Divider(),pw.SizedBox(height:12),pw.Text('AMOUNT RECEIVED',style:pw.TextStyle(fontSize:12,fontWeight:pw.FontWeight.bold)),pw.Text('INR ${entry['amount']}',style:pw.TextStyle(fontSize:26,fontWeight:pw.FontWeight.bold)),pw.SizedBox(height:30),pw.Text('Thank you for your business.'),pw.Spacer(),pw.Align(alignment:pw.Alignment.centerRight,child:pw.Text('Authorised Signature: __________________'))
  ]))));
  return doc.save();
 }
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('PDF Receipt')),body:PdfPreview(build:(format)=>pdfBytes(),actions:[PdfPreviewAction(icon:const Icon(Icons.share),onPressed:(context,build,_)async{final bytes=await build();await Printing.sharePdf(bytes:bytes,filename:'receipt_${entry['id']}.pdf');})]));
}
