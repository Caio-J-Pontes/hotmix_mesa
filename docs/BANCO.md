# Banco de dados

O aplicativo usa SQLite local no arquivo `hotmix.db`, com `sqflite`. O schema atual e a versao 3. A configuracao da conexao ativa `PRAGMA foreign_keys = ON`; a inicializacao cria o schema e popula dados ficticios, e a atualizacao do banco e executada pela migracao correspondente a versao antiga.

## Diagrama entidade-relacionamento

```mermaid
erDiagram
    USUARIOS {
        INTEGER id PK
        TEXT nome
        TEXT login UK
        TEXT senha_hash
        TEXT perfil
        INTEGER ativo
        TEXT criado_em
    }
    ESTOQUE {
        INTEGER id PK
        TEXT nome
        REAL quantidade
        REAL minimo
        TEXT unidade
    }
    PRODUTOS {
        INTEGER id PK
        TEXT nome
        TEXT categoria
        INTEGER preco_centavos
        TEXT emoji
        INTEGER ativo
        INTEGER estoque_id FK
        REAL consumo_por_unidade
    }
    CAIXAS {
        INTEGER id PK
        INTEGER usuario_abertura_id FK
        INTEGER usuario_fechamento_id FK
        INTEGER valor_inicial_centavos
        INTEGER valor_esperado_centavos
        INTEGER valor_contado_centavos
        INTEGER diferenca_centavos
        TEXT status
        TEXT aberto_em
        TEXT fechado_em
        TEXT justificativa
    }
    PEDIDOS {
        INTEGER id PK
        INTEGER usuario_id FK
        TEXT status
        INTEGER subtotal_centavos
        INTEGER total_centavos
        TEXT criado_em
        TEXT concluido_em
        TEXT cancelado_em
    }
    ITENS_PEDIDO {
        INTEGER id PK
        INTEGER pedido_id FK
        INTEGER produto_id FK
        REAL quantidade
        INTEGER preco_unit_centavos
        INTEGER subtotal_centavos
    }
    PAGAMENTOS {
        INTEGER id PK
        INTEGER pedido_id FK_UK
        INTEGER usuario_id FK
        INTEGER caixa_id FK
        TEXT forma_pagamento
        INTEGER valor_centavos
        TEXT status
        TEXT pago_em
    }
    MOVIMENTOS_ESTOQUE {
        INTEGER id PK
        INTEGER estoque_id FK
        INTEGER usuario_id FK
        INTEGER pedido_id FK
        TEXT tipo
        REAL quantidade
        TEXT motivo
        TEXT criado_em
    }
    MOVIMENTOS_CAIXA {
        INTEGER id PK
        INTEGER caixa_id FK
        INTEGER usuario_id FK
        TEXT tipo
        INTEGER valor_centavos
        TEXT descricao
        TEXT criado_em
    }

    USUARIOS ||--o{ CAIXAS : abre
    USUARIOS o|--o{ CAIXAS : fecha
    USUARIOS ||--o{ PEDIDOS : cria
    USUARIOS ||--o{ PAGAMENTOS : registra
    USUARIOS ||--o{ MOVIMENTOS_ESTOQUE : registra
    USUARIOS ||--o{ MOVIMENTOS_CAIXA : registra
    ESTOQUE o|--o{ PRODUTOS : vincula
    ESTOQUE ||--o{ MOVIMENTOS_ESTOQUE : movimenta
    PEDIDOS o|--o{ MOVIMENTOS_ESTOQUE : gera
    PEDIDOS ||--o{ ITENS_PEDIDO : contem
    PRODUTOS ||--o{ ITENS_PEDIDO : compoe
    PEDIDOS ||--o| PAGAMENTOS : recebe
    CAIXAS ||--o{ PAGAMENTOS : recebe
    CAIXAS ||--o{ MOVIMENTOS_CAIXA : movimenta
```

## Tabelas e regras

- `usuarios`: perfil limitado a `gerente`, `caixa`, `estoquista` ou `garcom`; `ativo` aceita apenas 0/1; login e unico. A senha e armazenada no formato `salt:hash`.
- `estoque`: quantidades e minimo nao podem ser negativos.
- `produtos`: preco em centavos nao negativo; estoque opcional; consumo por unidade deve ser maior que zero. Produtos inativos nao podem ser adicionados a novos pedidos.
- `pedidos`: status limitado a `pendente`, `em_andamento`, `concluido` ou `cancelado`; subtotais e totais nao negativos.
- `itens_pedido`: quantidade positiva, preco unitario congelado em centavos, subtotal nao negativo; excluir um pedido remove seus itens (`ON DELETE CASCADE`).
- `pagamentos`: uma linha no maximo por pedido (`pedido_id` unico); forma limitada a dinheiro, pix, debito ou credito; valor positivo; status `confirmado` ou `estornado`.
- `caixas`: status `aberto` ou `fechado`; valores monetarios em centavos. O indice unico parcial `ux_caixa_aberto` impede mais de um caixa aberto.
- `movimentos_estoque`: tipos `entrada` ou `saida`, quantidade positiva e motivo obrigatorio; `pedido_id` e opcional e vincula ao pedido as baixas de estoque feitas pela venda.
- `movimentos_caixa`: tipos `entrada`, `saida` ou `sangria`, valor positivo e descricao obrigatoria.

As chaves estrangeiras possuem indices para consulta e integridade referencial. `UNIQUE` em `usuarios.login` e `pagamentos.pedido_id` tambem cria indices unicos. Todos os status, tipos e formas de pagamento sao limitados por `CHECK` no schema.

## Valores e transacoes

- Campos monetarios terminados em `_centavos` sao `INTEGER`; por exemplo, R$ 12,50 e armazenado como `1250`.
- Estoque e `REAL`; datas sao texto ISO-8601.
- Finalizar pedido recalcula o total dos itens e, numa unica transacao, baixa o estoque aplicavel, grava o pagamento e conclui o pedido. Falha de saldo ou de caixa reverte a operacao.
- Estornar pedido concluido atualiza pagamento, pedido e estoque numa transacao. Apenas gerente pode estornar, e o caixa original precisa continuar aberto. A reposicao usa as quantidades das saidas vinculadas ao pedido, sem depender do vinculo ou consumo atual do produto.
- O caixa esperado e calculado como fundo inicial + pagamentos em dinheiro confirmados + entradas manuais - saidas - sangrias. Pix e cartoes nao afetam o dinheiro fisico.

## Permissoes e consultas

| Perfil | Recursos |
| --- | --- |
| `gerente` | Todos os recursos |
| `caixa` | Pedidos, pagamentos, caixa e relatorios |
| `estoquista` | Produtos e estoque |
| `garcom` | Pedidos |

A navegacao oculta os recursos nao autorizados e as telas tambem validam o perfil. Relatorios e dashboard sao consultas calculadas: vendas usam pagamentos confirmados no periodo, estornos ficam de fora, e fechamentos consultam os dados do caixa, pagamentos e movimentos. Nenhum resultado de relatorio e persistido em tabela.

## Migracao e testes

A versao 1 migra diretamente para o schema atual v3: os dados financeiros legados em reais sao arredondados para centavos; o primeiro usuario migrado de cada perfil recebe o login do proprio perfil (`gerente`, `caixa`, `estoquista` ou `garcom`), e os demais recebem `<perfil>_<id>` (por exemplo, `garcom_5`). Se for necessario criar um gerente de fallback, o login sera `gerente` quando estiver livre ou `gerente_migrado`. As contas migradas recebem a senha inicial de desenvolvimento `hotmix123`.

A migracao v2 para v3 adiciona `movimentos_estoque.pedido_id` e seu indice. Saidas cujo motivo segue o formato `Pedido #N` recebem o vinculo quando o pedido `N` existe. Esse historico permite estornar exatamente as quantidades baixadas, mesmo que o produto tenha mudado de estoque vinculado ou consumo por unidade.

Os testes usam bancos em memoria via `sqflite_common_ffi` e cobrem schema, constraints, migracao de dados, repositórios e regras de negocio:

```shell
flutter test
```
