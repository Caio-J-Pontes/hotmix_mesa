import 'package:sqflite/sqflite.dart';

import '../core/eventos.dart';
import 'database.dart';

class Produto {
  final int id;
  final String nome;
  final String categoria;
  final int precoCentavos;
  final String? emoji;
  final bool ativo;
  final int? estoqueId;
  final double consumoPorUnidade;

  const Produto({
    required this.id,
    required this.nome,
    required this.categoria,
    required this.precoCentavos,
    required this.emoji,
    required this.ativo,
    required this.estoqueId,
    required this.consumoPorUnidade,
  });

  factory Produto.fromMap(Map<String, Object?> mapa) => Produto(
        id: mapa['id'] as int,
        nome: mapa['nome'] as String,
        categoria: mapa['categoria'] as String,
        precoCentavos: mapa['preco_centavos'] as int,
        emoji: mapa['emoji'] as String?,
        ativo: mapa['ativo'] == 1,
        estoqueId: mapa['estoque_id'] as int?,
        consumoPorUnidade: (mapa['consumo_por_unidade'] as num).toDouble(),
      );
}

class ProdutoRepo {
  Future<List<Produto>> listar({String busca = '', bool? ativo}) async {
    final database = await AppDatabase.instance.db;
    final filtros = <String>[];
    final argumentos = <Object>[];
    if (ativo != null) {
      filtros.add('ativo = ?');
      argumentos.add(ativo ? 1 : 0);
    }
    if (busca.trim().isNotEmpty) {
      filtros.add('(nome LIKE ? OR categoria LIKE ?)');
      argumentos
        ..add('%${busca.trim()}%')
        ..add('%${busca.trim()}%');
    }
    final produtos = await database.query(
      'produtos',
      where: filtros.isEmpty ? null : filtros.join(' AND '),
      whereArgs: argumentos.isEmpty ? null : argumentos,
      orderBy: 'categoria COLLATE NOCASE, nome COLLATE NOCASE',
    );
    return produtos.map(Produto.fromMap).toList();
  }

  Future<Produto> criar({
    required String nome,
    required String categoria,
    required int precoCentavos,
    required String emoji,
    required int? estoqueId,
    required double consumoPorUnidade,
  }) async {
    _validar(nome, categoria, precoCentavos, consumoPorUnidade);
    final database = await AppDatabase.instance.db;
    final id = await database.insert('produtos', {
      'nome': nome.trim(),
      'categoria': categoria.trim(),
      'preco_centavos': precoCentavos,
      'emoji': emoji.trim().isEmpty ? null : emoji.trim(),
      'ativo': 1,
      'estoque_id': estoqueId,
      'consumo_por_unidade': consumoPorUnidade,
    });
    notificarMudanca();
    return (await _buscar(database, id))!;
  }

  Future<void> atualizar({
    required int id,
    required String nome,
    required String categoria,
    required int precoCentavos,
    required String emoji,
    required int? estoqueId,
    required double consumoPorUnidade,
  }) async {
    _validar(nome, categoria, precoCentavos, consumoPorUnidade);
    final database = await AppDatabase.instance.db;
    final alterados = await database.update(
      'produtos',
      {
        'nome': nome.trim(),
        'categoria': categoria.trim(),
        'preco_centavos': precoCentavos,
        'emoji': emoji.trim().isEmpty ? null : emoji.trim(),
        'estoque_id': estoqueId,
        'consumo_por_unidade': consumoPorUnidade,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (alterados == 0) throw StateError('Produto não encontrado.');
    notificarMudanca();
  }

  Future<void> definirAtivo(int id, bool ativo) async {
    final database = await AppDatabase.instance.db;
    final alterados = await database.update(
      'produtos',
      {'ativo': ativo ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (alterados == 0) throw StateError('Produto não encontrado.');
    notificarMudanca();
  }

  Future<Produto?> _buscar(Database database, int id) async {
    final linhas = await database.query(
      'produtos',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return linhas.isEmpty ? null : Produto.fromMap(linhas.first);
  }

  void _validar(
      String nome, String categoria, int precoCentavos, double consumo) {
    if (nome.trim().isEmpty) throw StateError('Informe o nome do produto.');
    if (categoria.trim().isEmpty) {
      throw StateError('Informe a categoria do produto.');
    }
    if (precoCentavos < 0) {
      throw StateError('O preço não pode ser negativo.');
    }
    if (!consumo.isFinite || consumo <= 0) {
      throw StateError('O consumo deve ser maior que zero.');
    }
  }
}
