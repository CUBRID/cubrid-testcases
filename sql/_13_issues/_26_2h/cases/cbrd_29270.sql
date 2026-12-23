/**
 *  This test case verifies CBRD-29270: a PL/CSQL body that calls a routine and leaves out an argument
 *  whose default is NULL fails to compile with a mismatch of the number of arguments.
 *
 *  The PL/CSQL compiler asks the server for the signature of the routine it calls. The server marked an
 *  argument as having a default when its default_value in _db_stored_procedure_args was not NULL, but
 *  DEFAULT NULL is stored as is_optional = 1 with a NULL default_value, so the compiler took the argument
 *  for a required one and refused the call. A call from SQL was not affected. The fix takes is_optional.
 *  Each case creates a caller that leaves out a DEFAULT NULL argument and then runs it, and the routines
 *  are listed from db_stored_procedure, so a build without the fix prints errors and a shorter list.
 *
 *  Coverage:
 *    Case 1: a function calls a function with b DEFAULT NULL and leaves out b (the reported scenario)
 *    Case 2: a DEFAULT NULL argument before a DEFAULT 5 argument, with one and with two arguments left out
 *    Case 3: a procedure calls a procedure with a DEFAULT NULL VARCHAR argument and leaves it out
 *    Case 4: every argument is DEFAULT NULL, with all and with some of them left out
 *    Case 5: the called routine is a Java stored function with a DEFAULT NULL argument
 *    Case 6: leaving out an argument without a default still fails, and the caller is not created
 */
drop table if exists c29270_log;
create table c29270_log (id int auto_increment primary key, v varchar(100));

create or replace function c29270_f0 (a int, b int default 0) return int as
begin
    return a * 100 + nvl (b, 7);
end;

create or replace function c29270_fn (a int, b int default null) return int as
begin
    return a * 100 + nvl (b, 7);
end;


evaluate 'Case 1: a function calls a function with b DEFAULT NULL and leaves out b; result = 107';
-- c29270_r0 calls the DEFAULT 0 twin, which compiled before the fix as well
create or replace function c29270_r0 (a int) return int as
begin
    return c29270_f0 (a);
end;

create or replace function c29270_rn (a int) return int as
begin
    return c29270_fn (a);
end;

-- c29270_rs calls c29270_fn through static SQL, which takes the SQL call path and compiled before the fix
create or replace function c29270_rs (a int) return int as
    r int;
begin
    select c29270_fn (a) into r from dual;
    return r;
end;

select c29270_fn (1), c29270_fn (1, 2), c29270_r0 (1), c29270_rn (1), c29270_rs (1) from dual;


evaluate 'Case 2: a DEFAULT NULL argument before a DEFAULT 5 argument; result = 1:N:5 and 1:2:5';
create or replace function c29270_m3 (a int, b int default null, c int default 5) return varchar as
begin
    return a || ':' || nvl (to_char (b), 'N') || ':' || c;
end;

create or replace function c29270_rm1 (a int) return varchar as
begin
    return c29270_m3 (a);
end;

create or replace function c29270_rm2 (a int) return varchar as
begin
    return c29270_m3 (a, 2);
end;

select c29270_rm1 (1), c29270_rm2 (1), c29270_m3 (1, 2, 3) from dual;


evaluate 'Case 3: a procedure calls a procedure with a DEFAULT NULL VARCHAR argument and leaves it out';
create or replace procedure c29270_pn (a int, b varchar default null) as
begin
    insert into c29270_log (v) values (a || ':' || nvl (b, 'N'));
end;

create or replace procedure c29270_rp (a int) as
begin
    c29270_pn (a);
    c29270_pn (a + 1, 'x');
end;

call c29270_rp (3);
select id, v from c29270_log order by id;


evaluate 'Case 4: every argument is DEFAULT NULL; result = NN, 4N and 42005';
create or replace function c29270_n2 (a int default null, b date default null) return varchar as
begin
    return nvl (to_char (a), 'N') || nvl (to_char (b, 'YYYY'), 'N');
end;

create or replace function c29270_rn0 return varchar as
begin
    return c29270_n2 ();
end;

create or replace function c29270_rn1 return varchar as
begin
    return c29270_n2 (4);
end;

create or replace function c29270_rn2 return varchar as
begin
    return c29270_n2 (4, date '2005-01-01');
end;

select c29270_rn0 (), c29270_rn1 (), c29270_rn2 () from dual;


evaluate 'Case 5: the called routine is a Java stored function with a DEFAULT NULL argument';
-- String.valueOf (Object) returns the string null for a NULL argument
create or replace function c29270_jv (a varchar default null) return varchar as
language java name 'java.lang.String.valueOf(java.lang.Object) return java.lang.String';

create or replace function c29270_rj (a varchar) return varchar as
begin
    return c29270_jv () || '/' || c29270_jv (a);
end;

select c29270_jv (), c29270_rj ('x') from dual;


evaluate 'Case 6: leaving out an argument without a default fails, and the caller is not created';
create or replace function c29270_rq (a int, b int) return int as
begin
    return a + b;
end;

create or replace function c29270_rr (a int) return int as
begin
    return c29270_rq (a);
end;

select sp_name, sp_type from db_stored_procedure where sp_name like 'c29270%' order by sp_name;


drop function c29270_r0, c29270_rn, c29270_rs, c29270_f0, c29270_fn;
drop function c29270_rm1, c29270_rm2, c29270_m3;
drop procedure c29270_rp, c29270_pn;
drop function c29270_rn0, c29270_rn1, c29270_rn2, c29270_n2;
drop function c29270_rj, c29270_jv;
drop function c29270_rq;
drop table c29270_log;
