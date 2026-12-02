-- Fatura da Família — estrutura do banco no Supabase
-- Cole tudo no SQL Editor do Supabase e clique em "Run". Pode rodar de novo sem problema.

create extension if not exists pgcrypto;

-- Família: o cartão (Nubank) e as regras da fatura
create table if not exists public.familias (
  id uuid primary key default gen_random_uuid(),
  nome text not null default 'Minha família',
  dono uuid not null default auth.uid() references auth.users(id) on delete cascade,
  cartao text not null default 'Nubank',
  fechamento int not null default 3 check (fechamento between 1 and 28),
  vencimento int not null default 10 check (vencimento between 1 and 31),
  codigo text not null unique default upper(substr(md5(gen_random_uuid()::text), 1, 6)),
  created_at timestamptz not null default now()
);

-- Quem tem login e pode usar o app daquela família
create table if not exists public.membros (
  familia_id uuid not null references public.familias(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  papel text not null default 'membro',
  created_at timestamptz not null default now(),
  primary key (familia_id, user_id)
);

-- Pessoas para quem as compras são feitas (não precisam ter login)
create table if not exists public.pessoas (
  id uuid primary key default gen_random_uuid(),
  familia_id uuid not null references public.familias(id) on delete cascade,
  nome text not null check (length(trim(nome)) between 1 and 40),
  cor text not null default '#9be7c4',
  is_dono boolean not null default false,
  ordem int not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.compras (
  id uuid primary key default gen_random_uuid(),
  familia_id uuid not null references public.familias(id) on delete cascade,
  descricao text not null default '',
  estabelecimento text not null default '',
  valor_centavos int not null check (valor_centavos > 0),
  data date not null default current_date,
  parcelas int not null default 1 check (parcelas between 1 and 48),
  para uuid[] not null check (cardinality(para) > 0),
  criado_por uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists compras_familia_data on public.compras (familia_id, data desc);

-- Quem já acertou a parte de cada fatura (mes = 'AAAA-MM' do fechamento)
create table if not exists public.acertos (
  id uuid primary key default gen_random_uuid(),
  familia_id uuid not null references public.familias(id) on delete cascade,
  mes text not null,
  pessoa_id uuid not null references public.pessoas(id) on delete cascade,
  pago boolean not null default true,
  updated_at timestamptz not null default now(),
  unique (familia_id, mes, pessoa_id)
);

-- Segurança: cada família só enxerga os próprios dados
create or replace function public.is_membro(fid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from membros where familia_id = fid and user_id = auth.uid());
$$;

alter table public.familias enable row level security;
alter table public.membros  enable row level security;
alter table public.pessoas  enable row level security;
alter table public.compras  enable row level security;
alter table public.acertos  enable row level security;

drop policy if exists familias_ler on public.familias;
create policy familias_ler on public.familias for select using (is_membro(id));
drop policy if exists familias_editar on public.familias;
create policy familias_editar on public.familias for update using (is_membro(id)) with check (is_membro(id));

drop policy if exists membros_ler on public.membros;
create policy membros_ler on public.membros for select using (is_membro(familia_id));

drop policy if exists pessoas_tudo on public.pessoas;
create policy pessoas_tudo on public.pessoas for all using (is_membro(familia_id)) with check (is_membro(familia_id));
drop policy if exists compras_tudo on public.compras;
create policy compras_tudo on public.compras for all using (is_membro(familia_id)) with check (is_membro(familia_id));
drop policy if exists acertos_tudo on public.acertos;
create policy acertos_tudo on public.acertos for all using (is_membro(familia_id)) with check (is_membro(familia_id));

-- Primeiro acesso: cria a família, a pessoa "dona" e os familiares de uma vez
create or replace function public.criar_familia(p_seu_nome text, p_pessoas text[])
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

-- Outra pessoa (ex.: o marido) entra na família com o código de convite
create or replace function public.entrar_familia(p_codigo text)
returns uuid language plpgsql security definer set search_path = public as $$
declare fid uuid;
begin
  if auth.uid() is null then raise exception 'precisa estar logado'; end if;
  select id into fid from familias where codigo = upper(trim(p_codigo));
  if fid is null then raise exception 'código não encontrado'; end if;
  insert into membros (familia_id, user_id) values (fid, auth.uid()) on conflict do nothing;
  return fid;
end $$;

-- Excluir a conta: apaga a família criada pela pessoa (pessoas, compras e acertos vão junto) e o login
create or replace function public.excluir_conta()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'precisa estar logado'; end if;
  delete from familias where dono = auth.uid();
  delete from auth.users where id = auth.uid();
end $$;

revoke execute on function public.excluir_conta() from public, anon;
grant execute on function public.excluir_conta() to authenticated;
grant execute on function public.criar_familia(text, text[]) to authenticated;
grant execute on function public.entrar_familia(text) to authenticated;

-- Atualização ao vivo entre os celulares
do $$
declare t text;
begin
  foreach t in array array['familias','pessoas','compras','acertos'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ===== Vários cartões e parcelas em andamento =====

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

-- ===== Cartão de outra pessoa =====
alter table public.cartoes add column if not exists titular_id uuid references public.pessoas(id) on delete set null;

-- ===== Renda, entradas, gastos fora do cartão e limite =====

-- Limite do cartão (opcional)
alter table public.cartoes add column if not exists limite_centavos int check (limite_centavos is null or limite_centavos >= 0);

-- Renda que se repete todo mês (salário, aluguel recebido, pensão...)
create table if not exists public.rendas (
  id uuid primary key default gen_random_uuid(),
  familia_id uuid not null references public.familias(id) on delete cascade,
  descricao text not null check (length(trim(descricao)) between 1 and 40),
  valor_centavos int not null check (valor_centavos > 0),
  dia int not null default 5 check (dia between 1 and 31),
  created_at timestamptz not null default now()
);

-- Dinheiro que entra ou sai fora do cartão de crédito (pix, débito, boleto, dinheiro...)
create table if not exists public.movimentos (
  id uuid primary key default gen_random_uuid(),
  familia_id uuid not null references public.familias(id) on delete cascade,
  entrada boolean not null default false,
  forma text not null default 'pix' check (forma in ('pix', 'debito', 'boleto', 'dinheiro', 'transferencia', 'outro')),
  descricao text not null default '',
  contraparte text not null default '',
  valor_centavos int not null check (valor_centavos > 0),
  data date not null default current_date,
  criado_por uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists movimentos_familia_data on public.movimentos (familia_id, data desc);

alter table public.rendas enable row level security;
alter table public.movimentos enable row level security;
drop policy if exists rendas_tudo on public.rendas;
create policy rendas_tudo on public.rendas for all using (is_membro(familia_id)) with check (is_membro(familia_id));
drop policy if exists movimentos_tudo on public.movimentos;
create policy movimentos_tudo on public.movimentos for all using (is_membro(familia_id)) with check (is_membro(familia_id));

do $$
declare t text;
begin
  foreach t in array array['rendas', 'movimentos'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- Módulos que cada pessoa escolhe usar (dá para ligar e desligar em Ajustes)
alter table public.familias add column if not exists usar_cartao boolean not null default true;
alter table public.familias add column if not exists usar_dinheiro boolean not null default false;

-- ===== Salário com frequência e saldo acumulado =====

alter table public.rendas add column if not exists frequencia text not null default 'mensal';
alter table public.rendas drop constraint if exists rendas_frequencia_ok;
alter table public.rendas add constraint rendas_frequencia_ok check (frequencia in ('mensal', 'quinzenal', 'semanal', 'diario'));
alter table public.rendas add column if not exists dia2 int check (dia2 is null or dia2 between 1 and 31);
alter table public.rendas add column if not exists dia_semana int check (dia_semana is null or dia_semana between 1 and 7);
alter table public.rendas add column if not exists inicio date;
update public.rendas set inicio = created_at::date where inicio is null;
alter table public.rendas alter column inicio set default current_date;
alter table public.rendas alter column inicio set not null;

-- Quanto a pessoa tinha quando começou a contar (conta + dinheiro em mãos)
alter table public.familias add column if not exists saldo_inicial_centavos int;
alter table public.familias add column if not exists saldo_inicial_em timestamptz;

-- ===== Compras pagas uma a uma =====
create table if not exists public.parcelas_pagas (
  id uuid primary key default gen_random_uuid(),
  familia_id uuid not null references public.familias(id) on delete cascade,
  compra_id uuid not null references public.compras(id) on delete cascade,
  mes text not null,               -- fatura ('AAAA-MM' do fechamento) em que a parcela caiu
  pessoa_id uuid not null references public.pessoas(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (compra_id, mes, pessoa_id)
);
alter table public.parcelas_pagas enable row level security;
drop policy if exists parcelas_pagas_tudo on public.parcelas_pagas;
create policy parcelas_pagas_tudo on public.parcelas_pagas for all using (is_membro(familia_id)) with check (is_membro(familia_id));
do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'parcelas_pagas') then
    alter publication supabase_realtime add table public.parcelas_pagas;
  end if;
end $$;
