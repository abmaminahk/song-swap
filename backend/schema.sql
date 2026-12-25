create schema if not exists song_swap;
revoke all on schema song_swap from public;
create table song_swap.games(code text primary key, host text not null, data jsonb not null, ver bigint not null default 1, made timestamptz not null default now());
create table song_swap.people(code text references song_swap.games on delete cascade, pid text, key_hash bytea not null, primary key(code,pid));
create table song_swap.items(code text references song_swap.games on delete cascade, kind text, id text, pid text not null, data jsonb not null, primary key(code,kind,id));
alter table song_swap.games enable row level security;
alter table song_swap.people enable row level security;
alter table song_swap.items enable row level security;
revoke all on all tables in schema song_swap from public;

create function public.song_swap_get(p_code text,p_ver bigint default 0,p_pid text default '',p_key text default '') returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare g song_swap.games; me text; k text; ph text;
begin
 select * into g from song_swap.games where code=p_code;
 if not found then return jsonb_build_object('exists',false); end if;
 if g.ver=p_ver then return jsonb_build_object('exists',true,'ver',g.ver); end if;
 select pid into me from song_swap.people where code=p_code and pid=p_pid and key_hash=sha256(convert_to(p_key,'UTF8'));
 ph:=g.data->>'phase';
 return jsonb_build_object('exists',true,'ver',g.ver,'game',g.data,
  'players',(select coalesce(jsonb_agg(data||jsonb_build_object('id',id) order by id),'[]') from song_swap.items where code=p_code and kind='player'),
  -- picks stay secret from everyone but their owner and the host
  'picks',(select coalesce(jsonb_agg(case when pid=me or g.host=me then data else jsonb_build_object('by',pid) end||jsonb_build_object('id',id) order by id),'[]') from song_swap.items where code=p_code and kind='pick'),
  -- answers stay secret until the reveal
  'votes',(select coalesce(jsonb_agg(case when pid=me or ph<>'song' then data else data-'v'-'rate'-'name' end||jsonb_build_object('id',id) order by id),'[]') from song_swap.items where code=p_code and kind='vote'));
end $$;

create function public.song_swap_set(p_code text,p_pid text,p_key text,p_kind text,p_id text,p_data jsonb) returns void
language plpgsql security definer set search_path='' as $$
declare g song_swap.games; h bytea:=sha256(convert_to(p_key,'UTF8')); known bytea; ph text;
begin
 if p_code!~'^[BCDFGHJKLMNPQRSTVWXZ]{4}$' or p_pid!~'^p[a-z0-9]{4,12}$' or length(p_key) not between 16 and 80 or jsonb_typeof(p_data) is distinct from 'object'
  or length(p_data::text)>(case p_kind when 'game' then 90000 else 12000 end) then raise exception 'bad_request'; end if;
 select * into g from song_swap.games where code=p_code for update;
 if not found then
  if p_kind<>'game' then raise exception 'no_game'; end if;
  delete from song_swap.games where made<now()-interval '2 days';
  if (select count(*) from song_swap.games where made>now()-interval '1 hour')>=200 then raise exception 'busy'; end if;
  insert into song_swap.games(code,host,data) values(p_code,p_pid,p_data);
  insert into song_swap.people values(p_code,p_pid,h);
  return;
 end if;
 ph:=g.data->>'phase';
 select key_hash into known from song_swap.people where code=p_code and pid=p_pid;
 if known is null then
  if p_kind<>'player' or ph<>'lobby' then raise exception 'not_allowed'; end if;
  if (select count(*) from song_swap.people where code=p_code)>=40 then raise exception 'full'; end if;
  insert into song_swap.people values(p_code,p_pid,h);
 elsif known<>h then raise exception 'not_allowed'; end if;
 if p_kind='game' then
  if g.host<>p_pid then raise exception 'not_allowed'; end if;
  update song_swap.games set data=p_data,ver=ver+1 where code=p_code; return;
 elsif p_kind='player' then
  if p_id<>p_pid or ph<>'lobby' then raise exception 'not_allowed'; end if;
  if not exists(select 1 from song_swap.items where code=p_code and kind='player' and id=p_id) and (select count(*) from song_swap.items where code=p_code and kind='player')>=8 then raise exception 'full'; end if;
 elsif p_kind='pick' then
  if ph<>'pick' or p_id<>(g.data->>'round')||'~'||p_pid then raise exception 'not_allowed'; end if;
 elsif p_kind='vote' then
  if ph<>'song' or p_id<>concat_ws('~',g.data->>'round',g.data->>'i',g.data->>'j',p_pid) then raise exception 'not_allowed'; end if;
 else raise exception 'bad_request'; end if;
 if p_kind in('pick','vote') then
  if not exists(select 1 from jsonb_array_elements(g.data->'players') x where x->>'id'=p_pid) then raise exception 'not_allowed'; end if;
  p_data:=p_data||jsonb_build_object('by',p_pid);
 end if;
 insert into song_swap.items values(p_code,p_kind,p_id,p_pid,p_data) on conflict(code,kind,id) do update set data=excluded.data;
 update song_swap.games set ver=ver+1 where code=p_code;
end $$;

create function public.song_swap_leave(p_code text,p_pid text,p_key text,p_id text) returns void
language plpgsql security definer set search_path='' as $$
declare hst text;
begin
 select host into hst from song_swap.games where code=p_code for update;
 if hst is null then return; end if;
 if not exists(select 1 from song_swap.people where code=p_code and pid=p_pid and key_hash=sha256(convert_to(p_key,'UTF8'))) or (p_id<>p_pid and hst<>p_pid) then raise exception 'not_allowed'; end if;
 delete from song_swap.items where code=p_code and kind='player' and id=p_id;
 update song_swap.games set ver=ver+1 where code=p_code;
end $$;
revoke all on function public.song_swap_get(text,bigint,text,text),public.song_swap_set(text,text,text,text,text,jsonb),public.song_swap_leave(text,text,text,text) from public;
grant execute on function public.song_swap_get(text,bigint,text,text),public.song_swap_set(text,text,text,text,text,jsonb),public.song_swap_leave(text,text,text,text) to anon,authenticated;
