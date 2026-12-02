-- Atualização: permite que cada pessoa exclua a própria conta e todos os dados dela.
create or replace function public.excluir_conta()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'precisa estar logado'; end if;
  delete from familias where dono = auth.uid();
  delete from auth.users where id = auth.uid();
end $$;

revoke execute on function public.excluir_conta() from public, anon;
grant execute on function public.excluir_conta() to authenticated;
