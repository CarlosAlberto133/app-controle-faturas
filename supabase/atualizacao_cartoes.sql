-- Atualização: vários cartões por conta + compras parceladas já em andamento.
-- Cole tudo no SQL Editor do Supabase e clique em Run. Pode rodar de novo sem problema.

-- Cartões (cada um com seus dias de fechamento e vencimento)
create table if not exists public.cartoes (
  id uuid primary key default gen_random_uuid(),
  familia_id uuid not null references public.familias(id) on delete cascade,
  nome text not null check (length(trim(nome)) between 1 and 30),
  fechamento int not null default 3 check (fechamento between 1 and 28),
  vencimento int not null default 10 check (vencimento between 1 and 31),
  cor text not null default '#820ad1',
  ordem int not null default 0,
  created_at timestamptz not null default now()
);

alter table public.cartoes enable row level security;
drop policy if exists cartoes_tudo on public.cartoes;
create policy cartoes_tudo on public.cartoes for all using (is_membro(familia_id)) with check (is_membro(familia_id));

-- Quem já usava o app ganha o cartão que estava configurado
insert into public.cartoes (familia_id, nome, fechamento, vencimento)
select f.id, f.cartao, f.fechamento, f.vencimento from public.familias f
where not exists (select 1 from public.cartoes c where c.familia_id = f.id);

-- Cada compra pertence a um cartão
alter table public.compras add column if not exists cartao_id uuid references public.cartoes(id);
update public.compras c set cartao_id = (
  select id from public.cartoes k where k.familia_id = c.familia_id order by k.ordem, k.created_at limit 1
) where cartao_id is null;
alter table public.compras alter column cartao_id set not null;

-- Compra parcelada que já estava em andamento: em qual parcela ela começa no app
alter table public.compras add column if not exists parcela_inicial int not null default 1;
alter table public.compras drop constraint if exists compras_parcela_inicial_ok;
alter table public.compras add constraint compras_parcela_inicial_ok check (parcela_inicial between 1 and parcelas);

-- "Acertado" passa a ser por cartão
alter table public.acertos add column if not exists cartao_id uuid references public.cartoes(id) on delete cascade;
update public.acertos a set cartao_id = (
  select id from public.cartoes k where k.familia_id = a.familia_id order by k.ordem, k.created_at limit 1
) where cartao_id is null;
alter table public.acertos alter column cartao_id set not null;
alter table public.acertos drop constraint if exists acertos_familia_id_mes_pessoa_id_key;
create unique index if not exists acertos_por_cartao on public.acertos (familia_id, cartao_id, mes, pessoa_id);

-- Primeiro acesso já cria o primeiro cartão
drop function if exists public.criar_familia(text, text[]);
create or replace function public.criar_familia(
  p_seu_nome text, p_pessoas text[],
  p_cartao text default 'Nubank', p_fechamento int default 3, p_vencimento int default 10
)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  fid uuid;
  cores text[] := array['#9be7c4','#ffd166','#a5b4fc','#f9a8d4','#7dd3fc','#d9f99d','#fdba74','#c4b5fd'];
  i int := 0;
  n text;
begin
  if auth.uid() is null then raise exception 'precisa estar logado'; end if;
  select familia_id into fid from membros where user_id = auth.uid() limit 1;
  if fid is not null then return fid; end if;

  insert into familias (dono) values (auth.uid()) returning id into fid;
  insert into membros (familia_id, user_id, papel) values (fid, auth.uid(), 'dono');
  insert into cartoes (familia_id, nome, fechamento, vencimento)
    values (fid, coalesce(nullif(trim(p_cartao), ''), 'Cartão'), coalesce(p_fechamento, 3), coalesce(p_vencimento, 10));
  insert into pessoas (familia_id, nome, cor, is_dono, ordem)
    values (fid, coalesce(nullif(trim(p_seu_nome), ''), 'Eu'), '#ff9f80', true, 0);
  foreach n in array coalesce(p_pessoas, '{}') loop
    if length(trim(n)) > 0 then
      i := i + 1;
      insert into pessoas (familia_id, nome, cor, ordem)
        values (fid, trim(n), cores[((i - 1) % array_length(cores, 1)) + 1], i);
    end if;
  end loop;
  return fid;
end $$;
grant execute on function public.criar_familia(text, text[], text, int, int) to authenticated;

-- Atualização ao vivo também para os cartões
do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'cartoes') then
    alter publication supabase_realtime add table public.cartoes;
  end if;
end $$;

-- Excluir a conta (caso ainda não tenha rodado a atualização anterior)
create or replace function public.excluir_conta()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'precisa estar logado'; end if;
  delete from familias where dono = auth.uid();
  delete from auth.users where id = auth.uid();
end $$;
revoke execute on function public.excluir_conta() from public, anon;
grant execute on function public.excluir_conta() to authenticated;
