-- Atualização: salário com frequência (mensal, quinzenal, semanal, diário) e saldo acumulado.
-- Cole no SQL Editor do Supabase e clique em Run. Pode rodar de novo sem problema.
-- (Rode antes o atualizacao_dinheiro.sql, se ainda não rodou.)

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
