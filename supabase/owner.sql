-- Executa DEPOIS de criar a conta do proprietário em Authentication > Users.
-- Substitui o e-mail; não uses uma palavra-passe aqui.
do $$
declare owner_id uuid;
begin
  select id into owner_id from auth.users where lower(email)=lower('SUBSTITUIR@EXEMPLO.COM');
  if owner_id is null then raise exception 'Cria primeiro a conta do administrador e altera o e-mail neste ficheiro.'; end if;
  insert into tb_private.members(user_id,role) values(owner_id,'owner') on conflict(user_id) do update set role='owner';
end; $$;
