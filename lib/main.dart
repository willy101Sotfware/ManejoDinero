import 'dart:convert';
import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

// Modelo de Datos
enum TransactionType { ingreso, gasto }

class Category {
  Category(this.id, this.name, this.icon);
  final int id;
  final String name;
  final IconData icon;

  static Category fromId(int id) {
    return all.firstWhere((cat) => cat.id == id);
  }

  static List<Category> all = [
    Category(0, 'Comida', Icons.restaurant),
    Category(1, 'Transporte', Icons.directions_car),
    Category(2, 'Ocio', Icons.movie),
    Category(3, 'Salud', Icons.local_hospital),
    Category(4, 'Otros', Icons.category),
  ];
}

class Transaction {
  Transaction(this.type, this.amount, this.categoryId, this.date, this.description);
  final TransactionType type;
  final double amount;
  final int categoryId;
  final DateTime date;
  final String description;

  Category get category => Category.fromId(categoryId);

  Map<String, dynamic> toJson() => {
    'type': type.index,
    'amount': amount,
    'categoryId': categoryId,
    'date': date.toIso8601String(),
    'description': description,
  };

  factory Transaction.fromJson(Map<String, dynamic> json) {
    return Transaction(
      TransactionType.values[json['type']],
      json['amount'],
      json['categoryId'],
      DateTime.parse(json['date']),
      json['description'],
    );
  }
}

class MoneyManagerApp extends StatefulWidget {
  const MoneyManagerApp({super.key});

  @override
  State<MoneyManagerApp> createState() => _MoneyManagerAppState();
}

class _MoneyManagerAppState extends State<MoneyManagerApp> {
  List<Transaction> transactions = [];
  double balance = 0.0;
  double savingsGoal = 0.0;

  // Categorías predefinidas
  final List<Category> categories = Category.all;

  late BannerAd bannerAd;
  bool adLoaded = false;

  @override
  void initState() {
    super.initState();
    MobileAds.instance.initialize();
    _loadData();
    _initAd();
  }

  void _initAd() {
    bannerAd = BannerAd(
      adUnitId: 'ca-app-pub-3940256099942544/6300978111', // Test Ad Unit ID
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          adLoaded = true;
          setState(() {});
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
        },
      ),
    );
    bannerAd.load();
  }

  Future<void> _loadData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    int currentMonth = DateTime.now().month;
    int lastMonth = prefs.getInt('lastMonth') ?? currentMonth;
    if (currentMonth != lastMonth) {
      // Resetear datos mensuales
      balance = 0.0;
      savingsGoal = 0.0;
      transactions.clear();
      prefs.setInt('lastMonth', currentMonth);
    } else {
      balance = prefs.getDouble('balance') ?? 0.0;
      savingsGoal = prefs.getDouble('savingsGoal') ?? 0.0;
      String? transactionsString = prefs.getString('transactions');
      if (transactionsString != null) {
        List<dynamic> jsonList = json.decode(transactionsString);
        transactions = jsonList.map((json) => Transaction.fromJson(json)).toList();
      }
    }
    setState(() {});
  }

  Future<void> _saveData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    prefs.setDouble('balance', balance);
    prefs.setDouble('savingsGoal', savingsGoal);
    String transactionsString = json.encode(transactions.map((t) => t.toJson()).toList());
    prefs.setString('transactions', transactionsString);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(
          title: const Text('Manejando Mi Dinero'),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            // Balance Total
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    const Text('Balance Total', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    Text('\$${balance.toStringAsFixed(0)}', style: TextStyle(fontSize: 36, color: balance >= 0 ? Colors.green : Colors.red)),
                  ],
                ),
              ),
            ),

            // Meta de Ahorro
            if (savingsGoal > 0)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      const Text('Meta de Ahorro', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      LinearProgressIndicator(value: balance / savingsGoal),
                      Text('Progreso: \$${balance.toStringAsFixed(0)} / \$${savingsGoal.toStringAsFixed(0)}'),
                    ],
                  ),
                ),
              ),

            // Gráfico Simple
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    const Text('Resumen Mensual', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    SizedBox(
                      height: 200,
                      child: PieChart(
                        PieChartData(
                          sections: [
                            PieChartSectionData(
                              color: Colors.green,
                              value: transactions.where((t) => t.type == TransactionType.ingreso).fold(0.0, (sum, t) => sum + t.amount),
                              title: 'Ingresos',
                            ),
                            PieChartSectionData(
                              color: Colors.red,
                              value: transactions.where((t) => t.type == TransactionType.gasto).fold(0.0, (sum, t) => sum + t.amount),
                              title: 'Gastos',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Lista de Transacciones
            const SizedBox(height: 20),
            const Text('Transacciones Recientes', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            for (var i = transactions.length - 1; i >= max(transactions.length - 10, 0); i--)
              Card(
                child: ListTile(
                  leading: Icon(transactions[i].category.icon),
                  title: Text('${transactions[i].type == TransactionType.ingreso ? '+' : '-'}\$${transactions[i].amount.toStringAsFixed(0)}'),
                  subtitle: Text('${transactions[i].category.name} - ${transactions[i].description}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(onPressed: () => _editTransaction(i), icon: const Icon(Icons.edit)),
                      IconButton(onPressed: () => _deleteTransaction(i), icon: const Icon(Icons.delete)),
                    ],
                  ),
                  onTap: () => _editTransaction(i),
                ),
              ),

            // Botones
            const SizedBox(height: 20),
            ElevatedButton(onPressed: () => _addTransaction(TransactionType.ingreso), child: const Text('Agregar Ingreso')),
            const SizedBox(height: 10),
            ElevatedButton(onPressed: () => _addTransaction(TransactionType.gasto), child: const Text('Agregar Gasto')),
            const SizedBox(height: 10),
            ElevatedButton(onPressed: _setSavingsGoal, child: const Text('Establecer Meta de Ahorro')),
          ],
        ),
      ),
    );
  }

  void _addTransaction(TransactionType type) {
    // Diálogo simple para agregar transacción
    showDialog(
      context: context,
      builder: (context) {
        TextEditingController amountController = TextEditingController();
        TextEditingController descriptionController = TextEditingController();
        Category? selectedCategory = categories.first;

        return AlertDialog(
          title: Text(type == TransactionType.ingreso ? 'Agregar Ingreso' : 'Agregar Gasto'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(decoration: const InputDecoration(labelText: 'Monto'), controller: amountController, keyboardType: TextInputType.number),
              TextField(decoration: const InputDecoration(labelText: 'Descripción'), controller: descriptionController),
              DropdownButton<Category>(
                value: selectedCategory,
                onChanged: (value) => selectedCategory = value!,
                items: categories.map((cat) => DropdownMenuItem(value: cat, child: Row(children: [Icon(cat.icon), const SizedBox(width: 8), Text(cat.name)]))).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
            TextButton(onPressed: () {
              double amount = double.tryParse(amountController.text) ?? 0;
              if (amount > 0) {
                transactions.add(Transaction(type, amount, selectedCategory!, DateTime.now(), descriptionController.text));
                balance += type == TransactionType.ingreso ? amount : -amount;
                if (savingsGoal > 0 && balance >= savingsGoal) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('¡Meta de ahorro alcanzada!')));
                }
              }
            Navigator.of(context).pop();
            setState(() {});
            _saveData();
            }, child: const Text('Agregar')),
          ],
        );
      },
    );
  }

  void _setSavingsGoal() {
    TextEditingController goalController = TextEditingController(text: savingsGoal.toString());
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Establecer Meta de Ahorro'),
        content: TextField(decoration: const InputDecoration(labelText: 'Monto'), controller: goalController, keyboardType: TextInputType.number),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
          TextButton(onPressed: () {
            savingsGoal = double.tryParse(goalController.text) ?? 0;
            Navigator.of(context).pop();
            setState(() {});
          }, child: const Text('Guardar')),
        ],
      ),
    );
  }

  void _deleteTransaction(int index) {
    balance -= transactions[index].type == TransactionType.ingreso ? transactions[index].amount : -transactions[index].amount;
    transactions.removeAt(index);
    setState(() {});
  }

  void _editTransaction(int index) {
    Transaction transaction = transactions[index];
    TextEditingController amountController = TextEditingController(text: transaction.amount.toString());
    TextEditingController descriptionController = TextEditingController(text: transaction.description);
    Category selectedCategory = transaction.category;
    TransactionType selectedType = transaction.type;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Editar Transacción'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<TransactionType>(
                value: selectedType,
                onChanged: (value) => selectedType = value!,
                items: const [
                  DropdownMenuItem(value: TransactionType.ingreso, child: Text('Ingreso')),
                  DropdownMenuItem(value: TransactionType.gasto, child: Text('Gasto')),
                ],
              ),
              TextField(decoration: const InputDecoration(labelText: 'Monto'), controller: amountController, keyboardType: TextInputType.number),
              TextField(decoration: const InputDecoration(labelText: 'Descripción'), controller: descriptionController),
              DropdownButton<Category>(
                value: selectedCategory,
                onChanged: (value) => selectedCategory = value!,
                items: categories.map((cat) => DropdownMenuItem(value: cat, child: Row(children: [Icon(cat.icon), const SizedBox(width: 8), Text(cat.name)]))).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
            TextButton(onPressed: () {
              double amount = double.tryParse(amountController.text) ?? transaction.amount;
              if (amount > 0) {
                balance -= transaction.type == TransactionType.ingreso ? transaction.amount : -transaction.amount;
                transactions[index] = Transaction(selectedType, amount, selectedCategory, transaction.date, descriptionController.text);
                balance += selectedType == TransactionType.ingreso ? amount : -amount;
                if (savingsGoal > 0 && balance >= savingsGoal) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('¡Meta de ahorro alcanzada!')));
                }
              }
              Navigator.of(context).pop();
              setState(() {});
            }, child: const Text('Guardar')),
          ],
        );
      },
    );
  }
}

void main() => runApp(const MoneyManagerApp());
