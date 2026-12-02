# Progresso do MVP Hot Mix

## Status atual

O MVP funcional cobre autenticação, cadastro, estoque, pedidos, pagamentos, caixa, dashboard e relatórios simples. Os dados são locais em SQLite; os relatórios são consultas calculadas, sem tabela persistida, PDF ou impressão. A navegação e as ações são controladas pelo perfil.

## Funcionalidades entregues

- [x] Banco SQLite v3 com seeds fictícios, integridade referencial, `CHECK`, índices e migrações de dados v1/v2.
- [x] Login, sessão, usuários, senha com salt e SHA-256, edição, desativação e troca de senha.
- [x] Produtos com preço em centavos e vínculo opcional ao estoque.
- [x] Estoque, bloqueio de saldo negativo, movimentos com operador/motivo e histórico.
- [x] Pedidos com pesquisa, itens, preço congelado, total recalculado, preparo e cancelamento.
- [x] Pagamento em dinheiro, Pix, débito ou crédito; baixa de estoque atômica e estorno autorizado.
- [x] Caixa com fundo, movimentos, esperado em dinheiro, fechamento, contagem e justificativa de diferença.
- [x] Início com vendas e pedidos concluídos do dia, estado do caixa, alerta de estoque baixo e último fechamento.
- [x] Relatórios de vendas por período e detalhes de fechamento com movimentos e formas de pagamento.
- [x] Permissões por perfil aplicadas à navegação e às telas protegidas.
- [x] Estados vazios e de erro nas listas e consultas; confirmações para cancelar, estornar e fechar caixa.
- [x] Testes SQLite em memória com `sqflite_common_ffi`, incluindo schema, migração, regras de negócio e fluxo ponta a ponta.

## Verificação

Na raiz do repositório:

```shell
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Última validação local desta revisão: `flutter clean` concluído; `flutter pub get` concluído; `flutter analyze` sem problemas; `flutter test` aprovado (55 passaram, 0 falharam); `flutter build apk --release` concluído. `ls -lh build/app/outputs/flutter-apk/app-release.apk` informou `50M` em `build/app/outputs/flutter-apk/app-release.apk`.

## Correções desta revisão

- Scaffold na tela de Produtos.
- Proteção do último gerente ativo e reativação de usuário.
- Tela de erro para falha ao abrir o banco.
- Fim do pisca nas telas de pedido, caixa e início.
- Descarte de pedido pendente vazio ao sair.
- Diálogos seguros com controllers próprios e erros inline.
- Estorno baseado em `pedido_id` nos movimentos de estoque (banco v3).
- Logins amigáveis por perfil na migração.

O teste ponta a ponta cobre login, abertura do caixa, pedido com dois produtos vinculados ao estoque, pagamento, baixa única, dashboard, sangria e fechamento com diferença. Antes de distribuir, validar também a instalação e a migração de uma cópia real do banco legado em dispositivo/emulador.

## Escopo não incluído

Mesas, reservas, escala de garçons, receitas, configurações avançadas, relatórios complexos, pagamento dividido, PDF e impressão não fazem parte do MVP.
