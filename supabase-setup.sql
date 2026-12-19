-- =====================================================================
--  Edvania Salgados — configuração do banco de dados (Supabase)
--  Cole TUDO isto em: Supabase → SQL Editor → New query → Run
--  Pode rodar mais de uma vez sem problema.
-- =====================================================================

-- 1) Tabela única que guarda produtos, clientes, pedidos e despesas
create table if not exists public.records (
  kind       text        not null,          -- 'product' | 'client' | 'order' | 'expense' | 'meta'
  id         text        not null,
  data       jsonb       not null,
  updated_at timestamptz not null default now(),
  primary key (kind, id)
);

-- 2) Segurança: só quem está LOGADO lê e escreve
alter table public.records enable row level security;

drop policy if exists "somente logados" on public.records;
create policy "somente logados"
  on public.records
  for all
  to authenticated
  using (true)
  with check (true);

-- 3) Numeração dos pedidos (#1, #2, #3…) sem repetir, mesmo com 2 aparelhos ao mesmo tempo
create sequence if not exists public.order_num_seq;

create or replace function public.next_order_num()
returns bigint
language sql
security definer
set search_path = public
as $$ select nextval('public.order_num_seq') $$;

-- usada depois de restaurar um backup, para a numeração continuar do maior número existente
create or replace function public.sync_order_seq()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare m bigint;
begin
  select coalesce(max((data->>'num')::bigint), 0) into m
  from public.records where kind = 'order';
  if m > 0 then
    perform setval('public.order_num_seq',
                   greatest(m, (select last_value from public.order_num_seq)), true);
  end if;
end $$;

revoke all on function public.next_order_num() from public, anon;
revoke all on function public.sync_order_seq() from public, anon;
grant execute on function public.next_order_num() to authenticated;
grant execute on function public.sync_order_seq() to authenticated;

-- 4) Tempo real: avisa todos os aparelhos quando algo muda
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'records'
  ) then
    alter publication supabase_realtime add table public.records;
  end if;
end $$;
