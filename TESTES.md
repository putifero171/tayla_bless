# Verificação da versão

Testado em Chromium com viewport de 390 × 844 e uma API Supabase simulada em memória (sem contas ou base de dados reais):

- Login e navegação da administração; navegação restrita do funcionário.
- Criação de artigo com fotografia comprimida.
- Venda de 3 unidades a 100 Db (saldo 7 de 10; 300 Db).
- Reposição de 5; saída manual de 2 sem aumento das vendas.
- Cálculo por quantidade restante.
- Rejeição de conflito de versão simulado sem alteração dos dados.
- Lista de utilizadores (simulada), exportação JSON e saída da sessão.
- Sem exceções JavaScript no cenário testado. Sintaxe dos scripts verificada com Node.

A API simulada não testa autenticação verdadeira, permissões no PostgreSQL nem execução do SQL. O ambiente não disponibilizou uma base de dados PostgreSQL/Supabase configurada. Os testes de integração de SQL, contas, revogação, persistência real e concorrência devem ser executados após a configuração e antes de usar dados comerciais. A publicação na Vercel também não foi realizada.
