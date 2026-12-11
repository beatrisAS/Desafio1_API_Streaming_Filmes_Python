-- =============================================================================
-- Desafio 04 · Analista de Dados · Tema 3: Streaming de Filmes (StreamPlay)
-- Banco: db_streaming_filmes
-- Modelo estrela: dim_filme + dim_usuario → fato_visualizacao
-- Conteúdo: Consultas 01 a 19, leituras e rascunhos de insight/recomendação.
-- Dados fictícios fornecidos pelo desafio; este arquivo apenas consulta os dados.
-- =============================================================================
-- =============================================================================

-- PERGUNTA DE NEGÓCIO
-- O plano do assinante (básico, padrão ou premium) muda quanto tempo ele assiste por sessão?
-- Métrica: fato_visualizacao.tempo_assistido_min
-- Categoria da tabela nova: dim_usuario.plano
-- Decisão apoiada: verificar se o tempo assistido é uma evidência útil para oferecer upgrade.
-- Se as médias forem muito próximas, não usar “premium assiste mais” como argumento de upgrade.

-- =============================================================================
-- SESSÃO SÍNCRONA · CONSULTAS 01 A 09
-- =============================================================================

-- =============================================================================
-- PASSO 2 · Banco e tabelas
-- =============================================================================

-- Consulta 01 · Selecionar o banco e listar as tabelas
USE db_streaming_filmes;
SHOW TABLES;

-- Consulta 02 · Conferir colunas, tipos e chaves
DESCRIBE fato_visualizacao;
DESCRIBE dim_filme;
DESCRIBE dim_usuario;

-- =============================================================================
-- PASSO 4 · Conferência do banco
-- =============================================================================

-- Consulta 03 · Quantidade de linhas por tabela
SELECT 'dim_filme' AS tabela, COUNT(*) AS linhas FROM dim_filme
UNION ALL
SELECT 'dim_usuario', COUNT(*) FROM dim_usuario
UNION ALL
SELECT 'fato_visualizacao', COUNT(*) FROM fato_visualizacao;

-- Consulta 04 · Conferir unicidade das chaves primárias
SELECT COUNT(*) AS linhas, COUNT(DISTINCT filme_id) AS ids_distintos
FROM dim_filme;

SELECT COUNT(*) AS linhas, COUNT(DISTINCT usuario_id) AS ids_distintos
FROM dim_usuario;

SELECT COUNT(*) AS linhas, COUNT(DISTINCT visualizacao_id) AS ids_distintos
FROM fato_visualizacao;

-- Consulta 05 · Conferir as chaves estrangeiras da fato
SELECT
    SUM(CASE WHEN f.filme_id IS NULL THEN 1 ELSE 0 END) AS fk_vazia,
    SUM(CASE WHEN f.filme_id IS NOT NULL AND d.filme_id IS NULL THEN 1 ELSE 0 END) AS fk_sem_cadastro
FROM fato_visualizacao AS f
LEFT JOIN dim_filme AS d ON f.filme_id = d.filme_id;

SELECT
    SUM(CASE WHEN f.usuario_id IS NULL THEN 1 ELSE 0 END) AS fk_vazia,
    SUM(CASE WHEN f.usuario_id IS NOT NULL AND u.usuario_id IS NULL THEN 1 ELSE 0 END) AS fk_sem_cadastro
FROM fato_visualizacao AS f
LEFT JOIN dim_usuario AS u ON f.usuario_id = u.usuario_id;

-- Consulta 06 · Verificar ausentes na métrica escolhida
SELECT COUNT(*) AS total,
       COUNT(tempo_assistido_min) AS preenchidos,
       COUNT(*) - COUNT(tempo_assistido_min) AS ausentes
FROM fato_visualizacao;

-- Leitura da conferência (valores esperados na base do desafio)
-- - dim_filme: 10.300 linhas; dim_usuario: 59.999; fato_visualizacao: 55.000.
-- - As contagens de linhas e IDs distintos são iguais nas três tabelas: PKs únicas.
-- - filme_id e usuario_id na fato não são nulos e encontram correspondência nas dimensões.
-- - tempo_assistido_min tem 55.000 valores preenchidos e 0 ausentes; o AVG considera todas as sessões.
-- - As colunas do esquema são NOT NULL. A consulta 06 verifica a métrica diretamente; as restrições
--   NOT NULL do DDL impedem ausentes nas demais colunas se o banco foi criado pelo script fornecido.

-- =============================================================================
-- PASSO 5 · Confirmar cardinalidade com SQL
-- =============================================================================

-- Consulta 07 · Quantidade de sessões por item da dimensão (cinco mais frequentes)
SELECT usuario_id, COUNT(*) AS registros
FROM fato_visualizacao
GROUP BY usuario_id
ORDER BY registros DESC
LIMIT 5;

SELECT filme_id, COUNT(*) AS registros
FROM fato_visualizacao
GROUP BY filme_id
ORDER BY registros DESC
LIMIT 5;

-- Consulta 08 · Comparar linhas da fato antes/depois do INNER JOIN com cada dimensão
SELECT
    (SELECT COUNT(*) FROM fato_visualizacao) AS linhas_fato,
    (SELECT COUNT(*)
     FROM fato_visualizacao AS f
     INNER JOIN dim_filme AS d ON f.filme_id = d.filme_id) AS linhas_depois_do_join;

SELECT
    (SELECT COUNT(*) FROM fato_visualizacao) AS linhas_fato,
    (SELECT COUNT(*)
     FROM fato_visualizacao AS f
     INNER JOIN dim_usuario AS u ON f.usuario_id = u.usuario_id) AS linhas_depois_do_join;

-- Leitura da cardinalidade
-- - dim_filme → fato_visualizacao: 55.000 linhas antes e depois do join. Relação 1:N confirmada.
--   No conjunto fornecido, filme_id 10127 aparece em 755 sessões.
-- - dim_usuario → fato_visualizacao: 55.000 linhas antes e depois do join. Relação 1:N confirmada.
--   O usuário 12033 aparece em até 7 sessões; há 59.999 usuários cadastrados para 55.000 sessões,
--   portanto existem usuários sem sessão (contagem detalhada nas Consultas 10 e 11).
-- - Como os joins não aumentam nem reduzem as linhas da fato, as chaves correspondem às dimensões
--   sem multiplicar nem descartar registros.

-- =============================================================================
-- PASSO 6 · Primeira consulta: INNER JOIN e agregação
-- =============================================================================

-- Consulta 09 · Tempo assistido por plano (categoria da tabela nova)
SELECT u.plano AS grupo,
       COUNT(*) AS registros,
       ROUND(AVG(f.tempo_assistido_min), 2) AS media,
       ROUND(STDDEV_SAMP(f.tempo_assistido_min), 2) AS desvio_padrao
FROM fato_visualizacao AS f
INNER JOIN dim_usuario AS u ON f.usuario_id = u.usuario_id
GROUP BY u.plano
ORDER BY media DESC;

-- Conferência manual de um grupo (premium)
SELECT ROUND(AVG(tempo_assistido_min), 2) AS media_premium_manual,
       COUNT(*) AS registros
FROM fato_visualizacao
WHERE usuario_id IN (
    SELECT usuario_id
    FROM dim_usuario
    WHERE plano = 'premium'
);
-- Resultado esperado: média 91,15 min e 10.912 sessões, igual à linha premium da Consulta 09.

-- =============================================================================
-- PASSO 7 · Insight da primeira consulta
-- =============================================================================

-- Leitura da Consulta 09 (resultados esperados na base fornecida)
-- - O plano premium tem a maior média: 91,15 min, contra 91,01 no básico e 90,73 no padrão.
--   A diferença entre a maior e a menor média é 0,42 minuto por sessão, menos de 0,5% da média.
-- - Os desvios padrão dos três planos ficam próximos de 35 minutos (aprox. 35,11 a 35,40), indicando
--   que as sessões variam bastante dentro de cada plano. Isso é uma descrição da dispersão, não um
--   teste de significância estatística.
-- - Decisão: nesta base, não há evidência descritiva para usar “premium assiste mais” como argumento
--   de upgrade. Para investigar outros padrões, podem ser analisados gênero, dispositivo e UF.

-- =============================================================================
-- SESSÃO ASSÍNCRONA · CONSULTAS 10 A 19
-- =============================================================================

-- =============================================================================
-- PASSO 8 · LEFT JOIN, RIGHT JOIN, múltiplos JOINs e subqueries
-- =============================================================================

-- Consulta 10 · Usuários sem nenhuma sessão (LEFT JOIN)
SELECT u.usuario_id,
       COUNT(f.visualizacao_id) AS registros
FROM dim_usuario AS u
LEFT JOIN fato_visualizacao AS f ON f.usuario_id = u.usuario_id
GROUP BY u.usuario_id
HAVING COUNT(f.visualizacao_id) = 0
ORDER BY u.usuario_id
LIMIT 10;

-- Consulta 10b · Usuários sem sessão e média de sessões por plano (apoio à leitura)
SELECT u.plano,
       COUNT(*) AS usuarios,
       SUM(CASE WHEN COALESCE(s.sessoes, 0) = 0 THEN 1 ELSE 0 END) AS sem_sessao,
       ROUND(100.0 * SUM(CASE WHEN COALESCE(s.sessoes, 0) = 0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_sem_sessao,
       ROUND(AVG(COALESCE(s.sessoes, 0)), 2) AS sessoes_por_usuario
FROM dim_usuario AS u
LEFT JOIN (
    SELECT usuario_id, COUNT(*) AS sessoes
    FROM fato_visualizacao
    GROUP BY usuario_id
) AS s ON s.usuario_id = u.usuario_id
GROUP BY u.plano
ORDER BY pct_sem_sessao DESC;

-- Consulta 10c · Quantos filmes do catálogo não têm nenhuma sessão (apoio à análise)
SELECT COUNT(*) AS filmes_sem_sessao
FROM (
    SELECT d.filme_id
    FROM dim_filme AS d
    LEFT JOIN fato_visualizacao AS f ON f.filme_id = d.filme_id
    GROUP BY d.filme_id
    HAVING COUNT(f.visualizacao_id) = 0
) AS sem_sessao;

-- Consulta 11 · Mesma contagem de usuários sem sessão, usando RIGHT JOIN
SELECT COUNT(*) AS usuarios_sem_sessao
FROM (
    SELECT u.usuario_id,
           COUNT(f.visualizacao_id) AS registros
    FROM fato_visualizacao AS f
    RIGHT JOIN dim_usuario AS u ON f.usuario_id = u.usuario_id
    GROUP BY u.usuario_id
    HAVING COUNT(f.visualizacao_id) = 0
) AS sem_sessao;

-- Consulta 12 · Métrica por gênero e plano (múltiplos JOINs + HAVING)
SELECT d.genero AS genero,
       u.plano AS plano,
       COUNT(*) AS registros,
       ROUND(AVG(f.tempo_assistido_min), 2) AS media,
       ROUND(STDDEV_SAMP(f.tempo_assistido_min), 2) AS desvio_padrao
FROM fato_visualizacao AS f
INNER JOIN dim_filme AS d ON f.filme_id = d.filme_id
INNER JOIN dim_usuario AS u ON f.usuario_id = u.usuario_id
GROUP BY d.genero, u.plano
HAVING COUNT(*) >= 10
ORDER BY media DESC;

-- Consulta 13 · Média e mediana do tempo assistido por plano
SELECT grupo,
       COUNT(*) AS registros,
       ROUND(AVG(x), 2) AS media,
       ROUND(AVG(CASE
           WHEN rn IN (FLOOR((qtd + 1) / 2), CEIL((qtd + 1) / 2)) THEN x
       END), 2) AS mediana
FROM (
    SELECT u.plano AS grupo,
           f.tempo_assistido_min AS x,
           ROW_NUMBER() OVER (PARTITION BY u.plano ORDER BY f.tempo_assistido_min) AS rn,
           COUNT(*) OVER (PARTITION BY u.plano) AS qtd
    FROM fato_visualizacao AS f
    INNER JOIN dim_usuario AS u ON f.usuario_id = u.usuario_id
    WHERE f.tempo_assistido_min IS NOT NULL
) AS t
GROUP BY grupo
ORDER BY media DESC;

-- Consulta 14 · Dez sessões com tempo assistido acima da média geral (subquery no WHERE)
SELECT f.visualizacao_id,
       f.tempo_assistido_min
FROM fato_visualizacao AS f
WHERE f.tempo_assistido_min > (
    SELECT AVG(tempo_assistido_min)
    FROM fato_visualizacao
)
ORDER BY f.tempo_assistido_min DESC, f.visualizacao_id
LIMIT 10;

-- Consulta 14b · Quantidade e percentual de sessões acima da média (apoio à leitura)
SELECT COUNT(*) AS sessoes_acima_da_media,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM fato_visualizacao), 1) AS pct_da_fato
FROM fato_visualizacao
WHERE tempo_assistido_min > (
    SELECT AVG(tempo_assistido_min)
    FROM fato_visualizacao
);

-- Consulta 14c · Contexto das dez sessões mais longas (apoio à leitura)
SELECT d.genero,
       d.duracao_min,
       f.dispositivo,
       f.concluido,
       f.tempo_assistido_min
FROM (
    SELECT visualizacao_id, filme_id, dispositivo, concluido, tempo_assistido_min
    FROM fato_visualizacao
    ORDER BY tempo_assistido_min DESC, visualizacao_id
    LIMIT 10
) AS f
INNER JOIN dim_filme AS d ON d.filme_id = f.filme_id
ORDER BY f.tempo_assistido_min DESC;

-- Consulta 15 · Planos cuja média supera a média geral (subquery no FROM)
SELECT g.grupo,
       g.registros,
       g.media
FROM (
    SELECT u.plano AS grupo,
           COUNT(*) AS registros,
           AVG(f.tempo_assistido_min) AS media
    FROM fato_visualizacao AS f
    INNER JOIN dim_usuario AS u ON f.usuario_id = u.usuario_id
    GROUP BY u.plano
) AS g
WHERE g.media > (
    SELECT AVG(tempo_assistido_min)
    FROM fato_visualizacao
)
ORDER BY g.media DESC;

-- Leitura das Consultas 10 a 15 (resultados esperados na base fornecida)
-- - Consultas 10 e 11: 24.094 de 59.999 usuários (40,2%) não têm sessões; ambas as formas de JOIN
--   devem produzir o mesmo total. A Consulta 10c encontra 557 filmes sem sessão entre 10.300.
-- - Consulta 10b: sem sessão por plano — básico 9.563/24.010 (39,8%); padrão 9.640/23.980 (40,2%);
--   premium 4.891/12.009 (40,7%). A média é de cerca de 0,9 sessão por cadastro em cada plano.
-- - Consulta 12: a maior média é ficção científica no plano padrão (92,60 min; 3.030 sessões).
--   As 24 combinações têm médias entre 87,39 e 92,60 min; a menor é documentário/premium.
--   A Consulta 13 mostra medianas de 87 a 88 min, próximas entre os planos.
-- - O maior desvio padrão da Consulta 12 é ficção científica/premium (36,41 min; 1.373 sessões).
--   A dispersão interna, cerca de 33,14 a 36,41 min, é muito maior que as diferenças entre médias.
-- - Consulta 14b: 25.958 sessões (47,2%) ficam acima da média geral (90,93 min).
--   Nas dez sessões mais longas, o tempo é 182 ou 183 min, todas concluídas, em filmes de 182 a 184 min.
-- - Consulta 15: básico (91,01) e premium (91,15) ficam ligeiramente acima da média geral; padrão (90,73), abaixo.
--   São diferenças pequenas e descritivas; não demonstram que o plano cause maior tempo assistido.

-- =============================================================================
-- PASSO 9 · Consultas de análise
-- =============================================================================

-- Consulta 16 · Base analítica com dimensões (LEFT JOIN para preservar a fato)
SELECT f.visualizacao_id,
       f.data_hora_inicio,
       f.tempo_assistido_min,
       f.dispositivo,
       f.concluido,
       d.genero,
       u.plano,
       u.uf
FROM fato_visualizacao AS f
LEFT JOIN dim_filme AS d ON f.filme_id = d.filme_id
LEFT JOIN dim_usuario AS u ON f.usuario_id = u.usuario_id;

-- Consulta 17a · Conferir se a base analítica preserva todas as linhas da fato
SELECT (SELECT COUNT(*) FROM fato_visualizacao) AS linhas_fato,
       (SELECT COUNT(*)
        FROM fato_visualizacao AS f
        LEFT JOIN dim_filme AS d ON f.filme_id = d.filme_id
        LEFT JOIN dim_usuario AS u ON f.usuario_id = u.usuario_id) AS linhas_analise;

-- Consulta 17b · Agregar a base analítica por plano e comparar com a Consulta 09
SELECT a.plano AS grupo,
       COUNT(*) AS registros,
       ROUND(AVG(a.tempo_assistido_min), 2) AS media
FROM (
    SELECT f.visualizacao_id,
           f.tempo_assistido_min,
           u.plano
    FROM fato_visualizacao AS f
    LEFT JOIN dim_filme AS d ON f.filme_id = d.filme_id
    LEFT JOIN dim_usuario AS u ON f.usuario_id = u.usuario_id
) AS a
GROUP BY a.plano
ORDER BY media DESC;

-- Leitura das Consultas 17a e 17b
-- - Esperado: 55.000 linhas na fato e 55.000 na consulta analítica; o LEFT JOIN não duplicou registros.
-- - A agregação 17b deve coincidir com a Consulta 09: premium 10.912/91,15; básico 22.100/91,01;
--   padrão 21.988/90,73.
-- - A métrica não tem ausentes. O mínimo é 2 e o máximo 183 minutos; são extremos possíveis dentro
--   da duração dos filmes, não valores impossíveis. Não foram removidos registros.

-- Consulta 18 · Evolução mensal (opcional, se fizer parte da análise)
SELECT DATE_FORMAT(data_hora_inicio, '%Y-%m') AS mes,
       COUNT(*) AS registros,
       ROUND(AVG(tempo_assistido_min), 2) AS media
FROM fato_visualizacao
GROUP BY DATE_FORMAT(data_hora_inicio, '%Y-%m')
ORDER BY mes;

-- Leitura da Consulta 18
-- - A base cobre 19 meses, de 2025-01 a 2026-07. Há 2.623 a 3.016 sessões por mês,
--   e a média mensal varia aproximadamente de 89,87 a 92,03 minutos. Não há tendência clara
--   de crescimento ou queda no período; os dados não explicam as causas das oscilações.

-- =============================================================================
-- PASSO 10 · Reconciliação com o Notebook do Desafio 02
-- =============================================================================

-- Consulta 19a · Contagem, média e desvio padrão amostral gerais
SELECT COUNT(tempo_assistido_min) AS preenchidos,
       ROUND(AVG(tempo_assistido_min), 2) AS media,
       ROUND(STDDEV_SAMP(tempo_assistido_min), 2) AS desvio_padrao
FROM fato_visualizacao;

-- Consulta 19b · Mediana geral
SELECT ROUND(AVG(x), 2) AS mediana
FROM (
    SELECT tempo_assistido_min AS x,
           ROW_NUMBER() OVER (ORDER BY tempo_assistido_min) AS rn,
           COUNT(*) OVER () AS qtd
    FROM fato_visualizacao
    WHERE tempo_assistido_min IS NOT NULL
) AS t
WHERE rn IN (FLOOR((qtd + 1) / 2), CEIL((qtd + 1) / 2));

-- Consulta 19c · Reconciliar com os valores do Desafio 02
-- Execute as Consultas 19a e 19b e compare os resultados com os valores do Notebook.
-- Referência esperada para a base completa: 55.000 preenchidos; média 90,93 min;
-- desvio padrão amostral 35,26 min; mediana 88 min.
-- Se o Notebook mostrar valores diferentes, confira se ele usou a mesma versão dos dados,
-- os mesmos filtros, a mesma população de linhas e desvio padrão amostral (n - 1).

-- Registro da reconciliação (preencher após executar o Notebook e o SQL):
-- Medida comparada: média / mediana / desvio padrão
-- Notebook (Desafio 02): __________
-- SQL (Consulta 19): __________
-- Bate? sim / não. Se não, causa investigada: __________

-- =============================================================================
-- RASCUNHO DE LEITURA PARA A PÁGINA DO DASHBOARD (passos 12 e 13)
-- Transfira e revise os textos no Power BI; confira cada número contra o SQL.
-- =============================================================================
-- Pergunta de negócio:
-- O plano do assinante (básico, padrão ou premium) muda quanto tempo ele assiste por sessão?
--
-- Insight novo (dim_usuario.plano):
-- O premium tem a maior média (91,15 min), apenas 0,42 minuto acima do padrão (90,73 min).
-- Os desvios padrão dos planos ficam perto de 35 min, mostrando grande variação entre sessões.
-- Nesta base fictícia, o plano não apresenta uma diferença descritiva relevante no tempo médio.
--
-- Evidência SQL: Consulta 09 — média e desvio padrão por plano; conferência manual do premium.
-- Evidência do Dashboard: gráfico de média de tempo assistido por plano, conferido contra a Consulta 09.
-- Recomendação: não usar “premium assiste mais” como argumento de upgrade com base nesses dados;
-- investigar outras dimensões, como gênero, dispositivo ou UF, antes de decidir ações de produto.
-- Limites: dados fictícios; análise descritiva, sem teste de significância nem inferência causal;
-- não foram removidas linhas; a reconciliação com o Notebook deve ser preenchida após a conferência.
-- =============================================================================
