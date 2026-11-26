CREATE TABLE jogadores (
    id_jogador    SERIAL       PRIMARY KEY,
    nickname      VARCHAR(30)  NOT NULL UNIQUE,
    email         VARCHAR(100) NOT NULL UNIQUE,
    senha         VARCHAR(50)  NOT NULL,         
    status_conta  VARCHAR(10)  NOT NULL DEFAULT 'ativo',
    data_cadastro TIMESTAMP    NOT NULL DEFAULT NOW(),
    CONSTRAINT ck_jogadores_status CHECK (status_conta IN ('ativo', 'inativo', 'banido')),
    CONSTRAINT ck_jogadores_email  CHECK (email LIKE '%_@_%._%')
);

CREATE TABLE modalidades (
    id_modalidade SERIAL       PRIMARY KEY,
    nome          VARCHAR(50)  NOT NULL UNIQUE,   
    descricao     VARCHAR(150)
);

CREATE TABLE torneios (
    id_torneio  SERIAL       PRIMARY KEY,
    nome        VARCHAR(80)  NOT NULL UNIQUE,
    data_inicio DATE         NOT NULL,
    data_fim    DATE         NOT NULL,
    CONSTRAINT ck_torneios_datas CHECK (data_fim >= data_inicio)
);

CREATE TABLE partidas (
    id_partida    SERIAL       PRIMARY KEY,
    titulo        VARCHAR(100) NOT NULL,         
    id_jogador    INT          NOT NULL,
    id_modalidade INT          NOT NULL,
    id_torneio    INT          NOT NULL,
    data_partida  TIMESTAMP    NOT NULL,       
    status        VARCHAR(15)  NOT NULL DEFAULT 'agendada',
    data_criacao  TIMESTAMP    NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_partidas_jogador    FOREIGN KEY (id_jogador)    REFERENCES jogadores(id_jogador),
    CONSTRAINT fk_partidas_modalidade FOREIGN KEY (id_modalidade) REFERENCES modalidades(id_modalidade),
    CONSTRAINT fk_partidas_torneio    FOREIGN KEY (id_torneio)    REFERENCES torneios(id_torneio),
    CONSTRAINT ck_partidas_status CHECK (status IN ('agendada', 'em_andamento', 'finalizada', 'cancelada')),
    CONSTRAINT uq_partidas_jogador_horario UNIQUE (id_jogador, data_partida)  -- evita conflito de horário
);

CREATE TABLE historico_partidas (
    id_historico SERIAL       PRIMARY KEY,
    id_partida   INT          NOT NULL,
    id_jogador   INT          NOT NULL,
    acao         VARCHAR(30)  NOT NULL,
    descricao    VARCHAR(200),
    data_registro TIMESTAMP   NOT NULL DEFAULT NOW(),

    CONSTRAINT fk_historico_partida FOREIGN KEY (id_partida)
        REFERENCES partidas(id_partida) DEFERRABLE INITIALLY DEFERRED,
    CONSTRAINT fk_historico_jogador FOREIGN KEY (id_jogador)
        REFERENCES jogadores(id_jogador),
    CONSTRAINT ck_historico_acao CHECK (acao IN ('CRIACAO', 'ATUALIZACAO', 'CANCELAMENTO'))
);


CREATE OR REPLACE FUNCTION fn_buscar_jogadores(p_termo TEXT)
RETURNS TABLE (
    r_id_jogador   INT,
    r_nickname     VARCHAR,
    r_email        VARCHAR,
    r_status_conta VARCHAR
)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT j.id_jogador, j.nickname, j.email, j.status_conta
    FROM   jogadores j
    WHERE  j.nickname ILIKE '%' || p_termo || '%'
       OR  j.email    ILIKE '%' || p_termo || '%'
    ORDER  BY j.nickname;
END;
$$;


CREATE OR REPLACE FUNCTION fn_validar_partida()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_status jogadores.status_conta%TYPE;
BEGIN
    SELECT status_conta INTO v_status
    FROM   jogadores
    WHERE  id_jogador = NEW.id_jogador;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Jogador % não encontrado. A partida deve estar vinculada a um jogador.', NEW.id_jogador;
    END IF;

    IF v_status <> 'ativo' THEN
        RAISE EXCEPTION 'Jogador % está % e não pode ser vinculado a uma nova partida.', NEW.id_jogador, v_status;
    END IF;

    NEW.data_criacao := NOW();

    INSERT INTO historico_partidas (id_partida, id_jogador, acao, descricao)
    VALUES (NEW.id_partida, NEW.id_jogador, 'CRIACAO',
            'Partida "' || NEW.titulo || '" criada para ' || TO_CHAR(NEW.data_partida, 'DD/MM/YYYY HH24:MI'));

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validar_partida
BEFORE INSERT ON partidas
FOR EACH ROW
EXECUTE FUNCTION fn_validar_partida();



INSERT INTO jogadores (nickname, email, senha, status_conta) VALUES
    ('ShadowBlade', 'shadow@email.com', 'senha123', 'ativo'),
    ('NovaQueen',   'nova@email.com',   'abc12345', 'ativo'),
    ('PixelHunter', 'pixel@email.com',  'pix@2026', 'ativo'),
    ('ToxicRage',   'toxic@email.com',  'rage0000', 'banido');   -- usado para testar o trigger

INSERT INTO modalidades (nome, descricao) VALUES
    ('FPS',   'Jogos de tiro em primeira pessoa'),
    ('MOBA',  'Arena de batalha multijogador online'),
    ('Luta',  'Jogos de combate um contra um');

INSERT INTO torneios (nome, data_inicio, data_fim) VALUES
    ('Copa SENAI de Games',   CURRENT_DATE,       CURRENT_DATE + 30),
    ('Liga Catarinense',      CURRENT_DATE + 10,  CURRENT_DATE + 60),
    ('Desafio Regional',      CURRENT_DATE + 20,  CURRENT_DATE + 90);

INSERT INTO partidas (titulo, id_jogador, id_modalidade, id_torneio, data_partida, status) VALUES
    ('ShadowBlade x NovaQueen - Semifinal', 1, 1, 1, NOW() + INTERVAL '3 days',  'agendada'),
    ('NovaQueen x PixelHunter - Grupo A',   2, 2, 2, NOW() + INTERVAL '10 days', 'agendada'),
    ('PixelHunter x ShadowBlade - Final',   3, 3, 3, NOW() + INTERVAL '1 day',   'agendada');


CREATE OR REPLACE VIEW vw_painel_principal AS
SELECT j.nickname,
       p.titulo        AS titulo_partida,
       m.nome          AS modalidade,
       p.data_partida,
       p.status        AS status_disputa
FROM   partidas    p
JOIN   jogadores   j ON j.id_jogador    = p.id_jogador
JOIN   modalidades m ON m.id_modalidade = p.id_modalidade;

CREATE OR REPLACE VIEW vw_cronograma_partidas AS
SELECT p.id_partida,
       p.titulo,
       p.status,
       p.data_partida,
       (p.data_partida::DATE - CURRENT_DATE) AS dias_restantes,
       j.nickname
FROM   partidas  p
JOIN   jogadores j ON j.id_jogador = p.id_jogador
ORDER  BY p.data_partida ASC;
