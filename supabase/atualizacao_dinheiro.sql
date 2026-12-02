-- Atualização: controle de todo o dinheiro (renda, entradas, gastos fora do cartão) e limite do cartão.
-- Cole no SQL Editor do Supabase e clique em Run. Pode rodar de novo sem problema.

-- Módulos que cada pessoa escolhe usar (dá para ligar e desligar em Ajustes)
alter table public.familias add column if not exists usar_cartao boolean not null default true;
alter table public.familias add column if not exists usar_dinheiro boolean not null default false;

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
