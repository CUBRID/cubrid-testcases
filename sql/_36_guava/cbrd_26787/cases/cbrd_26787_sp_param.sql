/**
 *  This test case verifies CBRD-26787: the DEFAULT of a stored procedure parameter follows
 *  the rules of a column DEFAULT.
 *
 *  A literal, or an expression that folds to a constant, is stored as its value. An
 *  expression that must be evaluated at each call is stored as its text with its compiled
 *  tree, and each call evaluates it - in a query the server evaluates it with the statement
 *  clock, in a CALL statement the client does. An expression without parentheses that does
 *  not fold stands for its value when the routine is created, as before; a legacy DEFAULT
 *  function such as SYS_DATETIME or USER inside it is refused. A parenthesized
 *  expression takes only the functions a column DEFAULT takes. The value of a DEFAULT is
 *  passed to the routine as an argument, so its type must be one an argument can have.
 *
 *  Coverage:
 *    Case 1:  a literal and an expression that folds are stored as values
 *    Case 2:  an expression evaluated at each call is stored as its text with a tree
 *    Case 3:  an expression without parentheses that does not fold is the value at creation,
 *             and one with a legacy DEFAULT function inside, or TO_CHAR over an argument that
 *             does not fold, is refused
 *    Case 4:  a parenthesized expression takes only the functions a column DEFAULT takes
 *    Case 5:  other refused parameter DEFAULTs
 *    Case 6:  a query evaluates the DEFAULT on each call with the statement clock
 *    Case 7:  a CALL statement evaluates the DEFAULT
 *    Case 8:  a call and a query in PL/CSQL evaluate the DEFAULT
 *    Case 9:  CREATE OR REPLACE changes the DEFAULT
 */

drop table if exists t_sp_rows, t_sp_val, t_sp_mark;

create table t_sp_rows (id int primary key);
insert into t_sp_rows values (1), (2), (3);
create table t_sp_val (n int, v varchar(100));


evaluate 'Case 1: a literal and an expression that folds are stored as values';
create function f_sp_val (a int default 5, b int default -3, c int default 1 + 1, d varchar default upper('abc'), e int default (1 + 1), f varchar default null, g varchar default 'SYS_DATE is a keyword') return int as begin return 1; end;
select arg_name, default_value, is_optional from db_stored_procedure_args where sp_name = 'f_sp_val' order by index_of;
select count(*) from _db_stored_procedure_args a where a.sp_of.sp_name = 'f_sp_val' and default_expr is not null;


evaluate 'Case 2: an expression evaluated at each call is stored as its text with a tree';
create function f_sp_res (a datetime default sys_datetime, b varchar default current_user, c varchar default to_char(sys_date, 'YYYY'), d varchar default (concat(user, '!')), e double default (rand()), f varchar default (sys_guid()), g bigint default (unix_timestamp() + 2), h varchar default (to_char(random()))) return int as begin return 1; end;
select arg_name, default_value from db_stored_procedure_args where sp_name = 'f_sp_res' order by index_of;
select count(*) from _db_stored_procedure_args a where a.sp_of.sp_name = 'f_sp_res' and default_expr is not null;


evaluate 'Case 3: an expression without parentheses that does not fold is the value at creation';
create function f_sp_bare (b double default rand(), c int default (random() + 5) / 10, d varchar default tz_offset('+09:00')) return int as begin return c; end;
select count(*) from _db_stored_procedure_args a where a.sp_of.sp_name = 'f_sp_bare' and default_expr is not null;
select arg_name, default_value from db_stored_procedure_args where sp_name = 'f_sp_bare' and arg_name = 'd' order by index_of;
-- a legacy DEFAULT function is evaluated at each call on its own, so it is refused inside such an expression
create function f_sp_bare_clk (a datetime default sys_datetime + 1) return int as begin return 1; end;
create function f_sp_bare_usr (e varchar default upper(user)) return int as begin return 1; end;
-- TO_CHAR over an argument that does not fold is refused, as in a column DEFAULT
create function f_sp_bare_tc (f varchar default to_char(random())) return int as begin return 1; end;
select count(*) from db_stored_procedure where sp_name in ('f_sp_bare_clk', 'f_sp_bare_usr', 'f_sp_bare_tc');
-- two statements call the routine: the value stored at creation is the same in both
insert into t_sp_val select 1, f_sp_bare() from db_root;
insert into t_sp_val select 2, f_sp_bare() from db_root;
select count(*), count(distinct v) from t_sp_val where n in (1, 2);
-- the expressions that 11.4 dumps write without parentheses keep their values
create function f_sp_dump (a varchar default upper('a'), b varchar default 'a' || 'b', c int default nvl(null, 1), d int default case when 1 = 1 then 2 else 3 end) return varchar as begin return a || ' ' || b || ' ' || c || ' ' || d; end;
select arg_name, default_value from db_stored_procedure_args where sp_name = 'f_sp_dump' order by index_of;
select f_sp_dump() from db_root;


evaluate 'Case 4: a parenthesized expression takes only the functions a column DEFAULT takes';
create function f_sp_bad1 (p varchar default (upper(user))) return int as begin return 1; end;
create function f_sp_bad2 (p varchar default (upper('a'))) return varchar as begin return p; end;
create function f_sp_bad4 (p int default (nvl(null, 1))) return int as begin return p; end;
create function f_sp_bad5 (p int default (case when 1 = 1 then 2 else 3 end)) return int as begin return p; end;
select count(*) from db_stored_procedure where sp_name like 'f\_sp\_bad%' escape '\';
-- || is taken in parentheses, as it is in a column DEFAULT, and folds to its value
create function f_sp_cat (p varchar default ('a' || 'b')) return varchar as begin return p; end;
select arg_name, default_value from db_stored_procedure_args where sp_name = 'f_sp_cat' order by index_of;
select f_sp_cat() from db_root;
-- so is a COLLATE (the PL/CSQL compiler does not take COLLATE in a parameter, so a Java routine)
create function f_sp_coll (p varchar default (('a' || 'b') collate utf8_en_ci), q varchar default (concat('a', 'b') collate utf8_en_ci)) return varchar as language java name 'SpEcho.echo2(java.lang.String, java.lang.String) return java.lang.String';
select arg_name, default_value from db_stored_procedure_args where sp_name = 'f_sp_coll' order by index_of;


evaluate 'Case 5: other refused parameter DEFAULTs';
-- a stored function, a name, a subquery, a type that does not fit, an OUT parameter and a required parameter after an optional one
create function f_sp_rf1 (p int default f_sp_val(1)) return int as begin return 1; end;
create function f_sp_rf2 (p int default q + 1) return int as begin return 1; end;
create function f_sp_rf3 (p int default (q + 1)) return int as begin return 1; end;
create function f_sp_rf4 (p int default (select 1)) return int as begin return 1; end;
create function f_sp_rf5 (p int default (sys_datetime)) return int as begin return 1; end;
create function f_sp_rf6 (p int default 'abc') return int as begin return 1; end;
create procedure f_sp_rf7 (p out int default 1) as begin p := 1; end;
create function f_sp_rf8 (p int default 1, q int) return int as begin return 1; end;
-- a BIT VARYING value is not a type an argument can have, for PL/CSQL and for Java
create function f_sp_rf9 (p varchar default (uuid())) return varchar as begin return p; end;
create function f_sp_rf10 (p varchar default (uuid())) return varchar as language java name 'SpEcho.echo(java.lang.String) return java.lang.String';
select count(*) from db_stored_procedure where sp_name like 'f\_sp\_rf%' escape '\';
-- the same UUID made a string is taken
create function f_sp_uuid (p varchar default (uuid_format(uuid()))) return varchar as language java name 'SpEcho.echo(java.lang.String) return java.lang.String';
select arg_name, default_value from db_stored_procedure_args where sp_name = 'f_sp_uuid' order by index_of;


evaluate 'Case 6: a query evaluates the DEFAULT on each call with the statement clock';
create function f_sp_lit (p int default 5) return int as begin return p; end;
create function f_sp_edl (p int default (1 + 1)) return int as begin return p; end;
create function f_sp_nul (p int default null) return int as begin return nvl(p, -1); end;
create function f_sp_usr (p varchar default (concat(user, '!'))) return varchar as begin return p; end;
create function f_sp_clk (p datetime default sys_datetime) return datetime as begin return p; end;
create function f_sp_rnd (p double default (rand())) return double as begin return p; end;
create function f_sp_vol (p varchar default (sys_guid())) return varchar as begin return p; end;
create function f_sp_ts (u int default (unix_timestamp()), s timestamp default (sys_timestamp)) return int as begin return case when u = unix_timestamp(s) then 1 else 0 end; end;
select f_sp_lit(), f_sp_lit(7), f_sp_edl(), f_sp_nul(), f_sp_usr() from db_root;
select f_sp_clk() = sys_datetime from db_root;
-- a STABLE DEFAULT has one value in a statement, a VOLATILE DEFAULT a value per row
select count(distinct f_sp_rnd()), count(distinct f_sp_vol()) from t_sp_rows;
-- each row waits one second, so the passing of time is the condition here: a clock read per row would give
-- f_sp_clk a value per row, and f_sp_ts checks that the two clock DEFAULTs of one call read the same clock
select count(*), count(distinct f_sp_clk()), count(distinct f_sp_ts()), min(f_sp_ts()) from t_sp_rows where sleep(1) = 0;


evaluate 'Case 7: a CALL statement evaluates the DEFAULT';
-- the mark is the clock of a statement that then waits a second, so a clock DEFAULT frozen when a function was
-- created is not after it, and the clock of a later call is
create table t_sp_mark (mk datetime);
create function f_sp_clk_ok (p datetime default sys_datetime) return int as m datetime; begin select max(mk) into m from t_sp_mark; return case when p > m then 1 else 0 end; end;
insert into t_sp_mark select sys_datetime from db_root where sleep(1) = 0;
call f_sp_lit();
call f_sp_edl();
call f_sp_nul();
call f_sp_usr();
call f_sp_clk_ok();


evaluate 'Case 8: a call and a query in PL/CSQL evaluate the DEFAULT';
create function f_sp_g_lit return int as begin return f_sp_lit(); end;
create function f_sp_g_nul return int as begin return f_sp_nul(); end;
create function f_sp_g_usr return varchar as begin return f_sp_usr(); end;
create function f_sp_g_clk return int as d datetime; m datetime; begin d := f_sp_clk(); select max(mk) into m from t_sp_mark; return case when d > m then 1 else 0 end; end;
create function f_sp_s_usr return varchar as v varchar; begin select f_sp_usr() into v from db_root; return v; end;
create function f_sp_s_vol return int as n int; begin select count(distinct f_sp_vol()) into n from t_sp_rows; return n; end;
select f_sp_g_lit(), f_sp_g_nul(), f_sp_g_usr(), f_sp_g_clk(), f_sp_s_usr(), f_sp_s_vol() from db_root;


evaluate 'Case 9: CREATE OR REPLACE changes the DEFAULT';
create or replace function f_sp_usr (p varchar default (concat(user, '?'))) return varchar as begin return p; end;
select f_sp_usr() from db_root;
create or replace function f_sp_usr (p varchar default 'x') return varchar as begin return p; end;
select f_sp_usr() from db_root;
select arg_name, default_value from db_stored_procedure_args where sp_name = 'f_sp_usr' order by index_of;
select count(*) from _db_stored_procedure_args a where a.sp_of.sp_name = 'f_sp_usr' and default_expr is not null;


drop function f_sp_val, f_sp_res, f_sp_bare, f_sp_dump, f_sp_cat, f_sp_coll, f_sp_uuid;
drop function f_sp_lit, f_sp_edl, f_sp_nul, f_sp_usr, f_sp_clk, f_sp_rnd, f_sp_vol, f_sp_ts, f_sp_clk_ok;
drop function f_sp_g_lit, f_sp_g_nul, f_sp_g_usr, f_sp_g_clk, f_sp_s_usr, f_sp_s_vol;
drop table t_sp_rows, t_sp_val, t_sp_mark;
