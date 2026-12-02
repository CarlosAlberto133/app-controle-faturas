-- Auditoria do banco da Fatura da Família
-- Cria 2 usuários de mentira (Ana e Beto), testa tudo o que o app faz e DESFAZ no final.
-- Não deixa nada salvo no banco. Cole no SQL Editor do Supabase e clique em Run.

create temp table if not exists _resultado (n int, ok boolean, teste text, detalhe text);
truncate _resultado;

do $$
declare
  ana uuid := gen_random_uuid();
  beto uuid := gen_random_uuid();
  fid uuid; fid2 uuid; cod text; mae uuid; pai uuid; dona uuid; cid uuid;
  n int; x text; b boolean;
  res jsonb := '[]';
begin
  begin
    insert into auth.users (id, aud, role, email) values
      (ana, 'authenticated', 'authenticated', 'ana.teste@exemplo.invalid'),
      (beto, 'authenticated', 'authenticated', 'beto.teste@exemplo.invalid');

    -- ===== Sem login =====
    perform set_config('role', 'anon', true);
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    select count(*) into n from familias;
    res := res || jsonb_build_object('t', 'Sem login não vê nenhuma família', 'ok', n = 0, 'd', n || ' visíveis');
    begin
      perform criar_familia('Hacker', array['X']);
      res := res || jsonb_build_object('t', 'Sem login não cria família', 'ok', false, 'd', 'deixou criar');
    exception when others then
      res := res || jsonb_build_object('t', 'Sem login não cria família', 'ok', true, 'd', sqlerrm);
    end;

    -- ===== Ana: primeiro acesso =====
    perform set_config('role', 'authenticated', true);
    perform set_config('request.jwt.claims', json_build_object('sub', ana, 'role', 'authenticated')::text, true);

    fid := criar_familia('Ana', array['Mãe', 'Pai', 'Irmã', '  ']);
    res := res || jsonb_build_object('t', 'Primeiro acesso cria a família', 'ok', fid is not null, 'd', coalesce(fid::text, 'nulo'));

    select count(*) into n from pessoas where familia_id = fid;
    res := res || jsonb_build_object('t', 'Cria você + 3 familiares (ignora nome vazio)', 'ok', n = 4, 'd', n || ' pessoas');

    select id, nome into dona, x from pessoas where familia_id = fid and is_dono;
    res := res || jsonb_build_object('t', 'Você fica marcada como dona do cartão', 'ok', x = 'Ana', 'd', coalesce(x, 'ninguém'));

    select count(distinct cor) into n from pessoas where familia_id = fid;
    res := res || jsonb_build_object('t', 'Cada pessoa ganha uma cor diferente', 'ok', n = 4, 'd', n || ' cores');

    select cartao || ' fecha ' || fechamento || ' vence ' || vencimento, codigo into x, cod from familias where id = fid;
    res := res || jsonb_build_object('t', 'Cartão único Nubank com datas padrão', 'ok', x = 'Nubank fecha 3 vence 10', 'd', x);
    res := res || jsonb_build_object('t', 'Código de convite de 6 caracteres', 'ok', length(cod) = 6, 'd', cod);

    fid2 := criar_familia('Ana', array['Outra']);
    res := res || jsonb_build_object('t', 'Tocar "Continuar" 2x não cria família duplicada', 'ok', fid2 = fid, 'd', 'mesma família: ' || (fid2 = fid));

    -- ===== Ana: pessoas =====
    insert into pessoas (familia_id, nome, cor, ordem) values (fid, 'Tia Rosa', '#fdba74', 5);
    update pessoas set nome = 'Mamãe' where familia_id = fid and nome = 'Mãe';
    select id into mae from pessoas where familia_id = fid and nome = 'Mamãe';
    select id into pai from pessoas where familia_id = fid and nome = 'Pai';
    res := res || jsonb_build_object('t', 'Adicionar e renomear pessoa', 'ok', mae is not null, 'd', 'Tia Rosa adicionada, Mãe -> Mamãe');
    delete from pessoas where familia_id = fid and nome = 'Tia Rosa';
    select count(*) into n from pessoas where familia_id = fid;
    res := res || jsonb_build_object('t', 'Remover pessoa', 'ok', n = 4, 'd', n || ' pessoas');

    -- ===== Ana: compras =====
    insert into compras (familia_id, descricao, estabelecimento, valor_centavos, data, parcelas, para)
      values (fid, 'Remédio', 'Drogasil', 12000, '2026-11-20', 3, array[mae, pai]) returning id into cid;
    select count(*) into n from compras where id = cid and criado_por = ana and estabelecimento = 'Drogasil';
    res := res || jsonb_build_object('t', 'Registrar compra com estabelecimento, parcelas e 2 pessoas', 'ok', n = 1, 'd', 'R$ 120,00 em 3x para Mamãe e Pai');

    update compras set estabelecimento = 'Drogaria SP' where id = cid;
    select estabelecimento into x from compras where id = cid;
    res := res || jsonb_build_object('t', 'Editar compra', 'ok', x = 'Drogaria SP', 'd', x);

    insert into compras (familia_id, estabelecimento, valor_centavos, data, para)
      values (fid, 'Padaria Real', 4790, current_date, array[dona]) returning id into cid;
    res := res || jsonb_build_object('t', 'Botão "É minha" (compra para a dona)', 'ok', cid is not null, 'd', 'R$ 47,90 na Padaria Real');
    delete from compras where id = cid;
    select count(*) into n from compras where familia_id = fid;
    res := res || jsonb_build_object('t', 'Excluir compra', 'ok', n = 1, 'd', n || ' compra restante');

    begin
      insert into compras (familia_id, valor_centavos, para) values (fid, 0, array[mae]);
      res := res || jsonb_build_object('t', 'Recusa compra de R$ 0,00', 'ok', false, 'd', 'aceitou');
    exception when others then
      res := res || jsonb_build_object('t', 'Recusa compra de R$ 0,00', 'ok', true, 'd', 'recusada');
    end;
    begin
      insert into compras (familia_id, valor_centavos, para) values (fid, 1000, '{}');
      res := res || jsonb_build_object('t', 'Recusa compra sem "para quem"', 'ok', false, 'd', 'aceitou');
    exception when others then
      res := res || jsonb_build_object('t', 'Recusa compra sem "para quem"', 'ok', true, 'd', 'recusada');
    end;

    -- ===== Ana: cartão e acertos =====
    update familias set fechamento = 5, vencimento = 12 where id = fid;
    select fechamento || '/' || vencimento into x from familias where id = fid;
    res := res || jsonb_build_object('t', 'Alterar dias de fechamento e vencimento', 'ok', x = '5/12', 'd', x);

    insert into acertos (familia_id, mes, pessoa_id, pago) values (fid, '2026-12', mae, true)
      on conflict (familia_id, mes, pessoa_id) do update set pago = excluded.pago;
    insert into acertos (familia_id, mes, pessoa_id, pago) values (fid, '2026-12', mae, false)
      on conflict (familia_id, mes, pessoa_id) do update set pago = excluded.pago;
    select count(*), bool_and(pago) into n, b from acertos where familia_id = fid;
    res := res || jsonb_build_object('t', 'Marcar e desmarcar "acertado"', 'ok', n = 1 and not b, 'd', n || ' registro, pago=' || b);

    -- ===== Beto: outra pessoa, ainda fora da família =====
    perform set_config('request.jwt.claims', json_build_object('sub', beto, 'role', 'authenticated')::text, true);
    select count(*) into n from familias;
    res := res || jsonb_build_object('t', 'Outra conta NÃO vê a família da Ana', 'ok', n = 0, 'd', n || ' visíveis');
    select count(*) into n from compras;
    res := res || jsonb_build_object('t', 'Outra conta NÃO vê as compras da Ana', 'ok', n = 0, 'd', n || ' visíveis');
    update familias set fechamento = 20 where id = fid;
    get diagnostics n = row_count;
    res := res || jsonb_build_object('t', 'Outra conta NÃO altera o cartão da Ana', 'ok', n = 0, 'd', n || ' alteradas');
    delete from compras where familia_id = fid;
    get diagnostics n = row_count;
    res := res || jsonb_build_object('t', 'Outra conta NÃO apaga compras da Ana', 'ok', n = 0, 'd', n || ' apagadas');
    begin
      insert into compras (familia_id, valor_centavos, para) values (fid, 999, array[mae]);
      res := res || jsonb_build_object('t', 'Outra conta NÃO registra compra na família da Ana', 'ok', false, 'd', 'deixou');
    exception when others then
      res := res || jsonb_build_object('t', 'Outra conta NÃO registra compra na família da Ana', 'ok', true, 'd', 'bloqueado');
    end;
    begin
      perform entrar_familia('ZZZZZZ');
      res := res || jsonb_build_object('t', 'Código de convite errado é recusado', 'ok', false, 'd', 'entrou');
    exception when others then
      res := res || jsonb_build_object('t', 'Código de convite errado é recusado', 'ok', true, 'd', sqlerrm);
    end;

    -- ===== Beto entra com o código =====
    fid2 := entrar_familia(' ' || lower(cod) || ' ');
    res := res || jsonb_build_object('t', 'Entrar com o código (minúsculo e com espaço)', 'ok', fid2 = fid, 'd', 'entrou: ' || (fid2 = fid));
    select count(*) into n from compras where familia_id = fid;
    res := res || jsonb_build_object('t', 'Depois do convite, vê as compras', 'ok', n = 1, 'd', n || ' compra');
    select count(*) into n from pessoas where familia_id = fid;
    res := res || jsonb_build_object('t', 'Depois do convite, vê as pessoas', 'ok', n = 4, 'd', n || ' pessoas');
    insert into compras (familia_id, estabelecimento, valor_centavos, para) values (fid, 'Farmácia', 2500, array[pai]);
    res := res || jsonb_build_object('t', 'Depois do convite, registra compras', 'ok', true, 'd', 'ok');

    -- ===== Tempo real =====
    select count(*) into n from pg_publication_tables
      where pubname = 'supabase_realtime' and tablename in ('familias', 'pessoas', 'compras', 'acertos');
    res := res || jsonb_build_object('t', 'Atualização ao vivo entre os celulares', 'ok', n = 4, 'd', n || ' de 4 tabelas');

    raise exception 'FIM_DO_TESTE';
  exception when others then
    if sqlerrm <> 'FIM_DO_TESTE' then
      res := res || jsonb_build_object('t', 'ERRO INESPERADO', 'ok', false, 'd', sqlerrm);
    end if;
  end;
  -- Aqui tudo o que foi criado acima já foi desfeito
  insert into _resultado
    select i, (e->>'ok')::boolean, e->>'t', e->>'d' from jsonb_array_elements(res) with ordinality as a(e, i);
end $$;

select n as "#", case when ok then 'OK' else 'FALHOU' end as resultado, teste, detalhe
from _resultado
union all
select 99, (select count(*) filter (where ok) || ' de ' || count(*) from _resultado), 'TOTAL',
  (select count(*) from auth.users where email like '%@exemplo.invalid') || ' usuários de teste sobrando (deve ser 0)'
order by 1;
