-- Atualização: cartão de outra pessoa (ex.: compra feita no cartão da mãe).
-- Cole no SQL Editor do Supabase e clique em Run. Pode rodar de novo sem problema.
-- titular_id vazio = o cartão é seu.
alter table public.cartoes add column if not exists titular_id uuid references public.pessoas(id) on delete set null;
