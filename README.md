# Hot Mix

Aplicativo Flutter de gestao de restaurante com banco SQLite local. O MVP cobre login, usuarios, produtos, estoque, pedidos, pagamentos, caixa, dashboard e relatorios simples. O aplicativo funciona offline e nao usa um gerenciador de estado externo.

## Requisitos

- Flutter 3.35 ou superior (Dart 3.9+).
- Android ou iOS para executar o aplicativo com o plugin SQLite.

## Executar e validar

Na raiz do projeto:

```shell
flutter pub get
flutter analyze
flutter test
flutter run
```

Para gerar um APK de depuracao:

```shell
flutter build apk --debug
```

O arquivo gerado fica em `build/app/outputs/flutter-apk/app-debug.apk`. Para executar no emulador ou dispositivo conectado, use `flutter run`.

O SQLite usa `sqflite`; os testes de repositório usam `sqflite_common_ffi`.

## Acessos de desenvolvimento

No primeiro inicio, sao criados estes usuarios ficticios. A senha inicial de todos e `hotmix123`:

| Login | Perfil |
| --- | --- |
| `gerente` | Gerente |
| `caixa` | Caixa |
| `estoquista` | Estoquista |
| `garcom` | Garcom |

Na tela de login, use o login `gerente` e a senha `hotmix123` para testar o perfil gerente; os demais logins da tabela usam a mesma senha inicial.

Troque as senhas antes de qualquer uso real. Senhas sao guardadas como `salt:hash` com SHA-256; nao ha senha em texto puro no banco. Contas podem ser desativadas, mas nao apagadas.

## Regras principais

- Valores monetarios sao armazenados em centavos (`INTEGER`); estoque usa `REAL` e datas, ISO-8601.
- Os itens congelam o preco no momento em que sao adicionados ao pedido. O total e recalculado a partir dos itens.
- Finalizar um pedido exige caixa aberto e baixa o estoque vinculado na mesma transacao que registra o pagamento e conclui o pedido. Cada baixa fica vinculada ao pedido; o estorno devolve as quantidades efetivamente baixadas, mesmo que o produto tenha sido alterado depois.
- O caixa esperado inclui apenas dinheiro fisico e movimentos manuais. Pix e cartoes ficam separados.
- O Inicio mostra pagamentos confirmados e pedidos concluidos do dia, situacao do caixa, estoque baixo e o ultimo fechamento.
- Relatorios simples de vendas por periodo e fechamento ficam em Mais para gerente e caixa; os dados sao calculados na consulta, sem tabela ou PDF.
- As permissoes dependem do perfil. O gerente tem acesso total; caixa opera pedidos, caixa e relatorios; estoquista opera produtos e estoque; garcom opera pedidos.
- O esquema e as regras do banco estao em [docs/BANCO.md](docs/BANCO.md).

## Escopo

Nao fazem parte deste MVP: mesas e reservas, escala de garcons, receitas, configuracoes avancadas, relatorios complexos, exportacao/impressao e pagamento dividido.

O banco `hotmix.db` fica no armazenamento privado do aplicativo. O schema atual e a versao 3. Bancos legados v1 migram diretamente para o schema atual; o primeiro usuario de cada perfil recebe o login do perfil (`gerente`, `caixa`, `estoquista` ou `garcom`) e usuarios adicionais recebem `<perfil>_<id>` (por exemplo, `garcom_5`). Se a migracao precisar criar um gerente de fallback, usa `gerente` se estiver livre ou `gerente_migrado`. A senha inicial de desenvolvimento das contas migradas e `hotmix123`. Bancos v2 recebem o campo `pedido_id` nos movimentos de estoque, com preenchimento retroativo a partir do motivo `Pedido #N`.
