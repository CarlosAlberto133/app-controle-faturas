-- Atualização: marcar como paga cada compra (cada parcela) separadamente, por pessoa.
-- Cole no SQL Editor do Supabase e clique em Run. Pode rodar de novo sem problema.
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
