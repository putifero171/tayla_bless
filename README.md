# Tayla Bless — gestão de stock online

Aplicação web privada para uma pequena loja, em português e em dobras de São Tomé e Príncipe (STN / Db). Sem POS: regista quantidades vendidas ou quantidades que ficaram. As entradas e saídas manuais não contam como vendas.

## 1. Criar a base de dados

1. Abre https://supabase.com/dashboard e cria um projeto **dedicado** à Tayla Bless. Guarda a palavra-passe da base de dados num gestor de palavras-passe.
2. No SQL Editor, abre e executa todo o ficheiro `supabase/setup.sql`.
3. Em Authentication → Providers / Sign In, mantém o acesso por e-mail e palavra-passe ativo e desativa o registo público de novos utilizadores (Allow new users to sign up). Não atives logins anónimos.
4. Em Authentication → Users, cria a conta da administração (com e-mail confirmado e uma palavra-passe forte). Não partilhes a palavra-passe da conta.
5. Abre `supabase/owner.sql`, substitui `SUBSTITUIR@EXEMPLO.COM` pelo e-mail dessa conta e executa o SQL. A conta fica autorizada como administração.
6. Em Connect ou Settings → API Keys, copia o **Project URL** e a **Publishable key** (ou a chave pública legacy `anon`). Edita `public/config.js` e substitui os dois valores de exemplo. **Nunca** coloques a chave `service_role`, secret key ou a palavra-passe da base de dados nesse ficheiro.

## 2. Publicar o website (GitHub + Vercel)

1. Cria um repositório GitHub privado chamado `tayla-bless-stock`. Envia o conteúdo desta pasta (não a pasta exterior nem o ZIP), de forma que `vercel.json`, `public/` e `supabase/` estejam na raiz.
2. Abre https://vercel.com/new e importa o repositório. Usa um plano que permita utilização comercial (por exemplo, Pro; verifica as condições atuais). O plano Hobby não é destinado a uso comercial.
3. Em Framework Preset seleciona Other, Root Directory = raiz do repositório. O ficheiro `vercel.json` indica que a pasta publicada é `public` e não há comando de build. Clica Deploy.
4. Abre o URL gerado. Introduz o e-mail e a palavra-passe da administração. O site não é uma loja pública: os dados só são devolvidos pelo Supabase a contas autorizadas.
5. No iPhone, abre no Safari → Partilhar → Adicionar ao ecrã principal. No Android, usa a opção equivalente do navegador. Esta aplicação necessita de internet para ler e guardar dados; não é uma aplicação offline nem tem sincronização offline.

A demonstração permite testar a interface com dados fictícios, temporários e sem guardar informações reais. O URL e a chave pública têm de ser configurados antes de o login funcionar. O ficheiro SQL não deve estar dentro da pasta `public`.

## 3. Adicionar funcionários

Cria uma conta separada por pessoa em Supabase Authentication → Users. Depois, entra na Tayla Bless como administração → Utilizadores → Autorizar funcionário, introduz o e-mail da conta criada. Os funcionários podem consultar as vendas (incluindo custos e lucro bruto), adicionar/editar produtos, registar vendas e movimentos de stock. Só a administração pode gerir acessos ou importar cópias. Os relatórios CSV podem ser exportados por ambos. Para revogar o acesso, usa Retirar acesso; a conta não consegue voltar a ler ou guardar a loja, mas a revogação não apaga dados já consultados ou exportados anteriormente.

## 4. Utilizar diariamente

- Stock → Novo artigo: fotografia, nome, referência, categoria, tamanho, cor, custo, preço de venda e quantidade inicial. Uma variante de tamanho/cor = um artigo.
- Stock → Repor: adicionar quantidade recebida. Se o custo mudou, edita o custo do artigo; o cálculo do lucro usa o custo registado no momento de cada venda, não FIFO ou custo médio por lote.
- Stock → Saída / esgotar: perdas, danos ou outras saídas que não são vendas. Para peças vendidas, usa Registar vendas.
- Registar vendas: escolhe a data e o modo de introdução (vendeu ou ficou); deixa linhas sem alterações em branco. Se usares a contagem restante, regista primeiro as entradas e saídas não relacionadas com vendas. A app usa o stock atual, não reconstrói saldos históricos para datas passadas. Regista apenas vendas ainda não guardadas. Não conta clientes nem processa pagamentos.
- Histórico: filtra por dia e exporta CSV. Resumo: vendas de hoje, acumuladas, unidades, valor de stock e lucro bruto estimado antes de despesas/impostos. Datas seguem o fuso horário de São Tomé.
- Atualizar: lê o estado mais recente. O ecrã também consulta automaticamente a base de dados a cada 30 segundos quando não há alterações pendentes. Se outra pessoa guardar primeiro, a tua versão é rejeitada sem sobrescrever o stock. Atualiza, verifica o histórico e volta a introduzir apenas quantidades ainda não registadas. Em caso de erro de rede, verifica o histórico antes de repetir uma operação.
- Cópias (administração): exporta o JSON e guarda-o fora do sistema. Podes importar um backup da versão anterior `Tayla_Bless_Stock.html`, exclusivamente quando a loja online estiver vazia. A importação também valida o histórico e o saldo. Se uma cópia não passar a validação, não alteres o SQL para contornar a validação; verifica os dados primeiro.

## 5. Teste antes de usar com dados reais

Usa um projeto de teste ou artigos fictícios: cria 10 peças a 100 Db, custo 40 Db; regista venda de 3 e confirma saldo 7, vendas 300 Db e lucro bruto 180 Db. Repõe 5; retira 2 por dano e confirma saldo 10 sem aumentar vendas. Abre dois dispositivos na mesma conta ou contas autorizadas: tenta guardar alterações simultâneas e confirma que uma versão obsoleta é rejeitada. Confirma também que uma conta não autorizada não vê os dados e que a função Utilizadores só é acessível pela administração. Testa a fotografia e o backup. Não uses dados comerciais reais antes de confirmar estes testes no Supabase e Vercel reais.

## Implementação e limites

Frontend estático, SDK Supabase JS 2.49.4 via CDN, Supabase Auth e funções PostgreSQL autorizadas com RLS; sem acesso direto às tabelas privadas. O SQL verifica saldos, histórico imutável, permissão de acesso e revisão de gravação dentro de uma transação. As fotografias são comprimidas no navegador e armazenadas em conjunto com os artigos na base de dados, não em buckets públicos. A implementação usa um único documento JSON versionado para uma única loja pequena (limite de 12 MB do documento, 2.000 artigos e 50.000 movimentos; o limite de imagens e do serviço pode ser atingido antes). Se a loja crescer, migra para tabelas de artigos/movimentos e armazenamento privado de imagens. Exporta backups regularmente. Não existe faturação fiscal certificada, contabilidade completa, devolução formal, modo offline ou pagamento eletrónico. O sistema não substitui uma contabilidade profissional.

Não é necessário Node para publicar. Para testar a interface localmente depois da configuração: `python -m http.server 8000 --directory public` e visita `http://localhost:8000`. O login requer acesso à internet e à base de dados configurada.
