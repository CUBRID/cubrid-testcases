/**
 *  This test case verifies CBRD-28664: do not send the first result page of a SELECT run by a stored routine
 *
 *  A stored routine reads the result of its SELECT with its server-side cursor. Since CBRD-28664 the server
 *  no longer sends the first page of that result with the execution reply, and the CAS opens its cursor
 *  without copying the page. A SELECT run directly by the client still gets the first page. The cases check
 *  that PL/CSQL routines read the same rows as before, with no row, rows within one page, rows over many
 *  pages, and rows larger than a page. Each routine prints the count, the sums, and a sum weighted by the
 *  position of each row, and a client SELECT right before it prints the same values, so the two must match.
 *  The Java SP and the cursors returned to the client are in the shell TC
 *  shell/_40_guava/cbrd_28664 of cubrid-testcases-private-ex.
 *
 *  Coverage:
 *    Case 1:  a cursor FOR loop over a static SELECT reads no row, one page, and many pages of rows
 *    Case 2:  a cursor FOR loop reads rows larger than a page
 *    Case 3:  an explicit cursor reads with OPEN, FETCH and CLOSE and counts the rows with ROWCOUNT
 *    Case 4:  SELECT INTO reads one row, raises NO_DATA_FOUND for no row and TOO_MANY_ROWS for many rows
 *    Case 5:  dynamic SQL reads with EXECUTE IMMEDIATE INTO and with OPEN FOR a dynamic SELECT
 *    Case 6:  a routine called for each row of a client SELECT runs its own SELECT in each call
 *    Case 7:  in one transaction a routine reads the rows that the transaction inserted, and after ROLLBACK
 *             it no longer reads them
 */

drop table if exists t28664_n, t28664_w;

-- 3000 rows of 200-byte strings: the result of a full SELECT takes about 40 list file pages of 16K,
-- far more than the one page that the execution reply would carry
-- s ends with a, zero-padded to 10 digits, so a row read with the wrong s shows in the decoded sum
create table t28664_n (a int, s varchar(300));
insert into t28664_n select rownum, repeat('x', 190) || lpad(rownum, 10, '0') from db_class x, db_class y, db_class z limit 3000;
-- with the index ORDER BY a reads in index order and needs no sort: with test_mode, a SELECT ... ORDER BY that a routine
-- runs on these rows takes a parallel sort, which stops a debug server on an assertion of the count of list files,
-- a separate issue that this TC does not cover
create index i28664_n_a on t28664_n (a);
-- 3 rows of 20000 bytes: each row is larger than a 16K page and takes overflow pages
create table t28664_w (a int, s varchar(30000));
insert into t28664_w select rownum, repeat(chr(96 + rownum), 20000) from db_class limit 3;

-- f28664_loop (n) returns, for the rows with a <= n in the order of a:
-- count, sum of a, sum of the lengths, sum of position * a, and sum of the numbers decoded from the end of s
create or replace function f28664_loop(n int) return varchar as
  c int := 0;
  sm bigint := 0;
  ln bigint := 0;
  wsm bigint := 0;
  dsm bigint := 0;
begin
  for r in (select a, s from t28664_n where a <= n order by a) loop
    c := c + 1;
    sm := sm + r.a;
    ln := ln + length(r.s);
    wsm := wsm + c * r.a;
    dsm := dsm + cast(substr(r.s, 191, 10) as bigint);
  end loop;
  return c || ',' || sm || ',' || ln || ',' || wsm || ',' || dsm;
end;

-- f28664_loop_w returns a:length:first character:last character of each row of t28664_w in the order of a
create or replace function f28664_loop_w return varchar as
  v varchar := '';
begin
  for r in (select a, s from t28664_w order by a) loop
    v := v || r.a || ':' || length(r.s) || ':' || substr(r.s, 1, 1) || ':' || substr(r.s, 20000, 1) || ' ';
  end loop;
  return v;
end;

-- f28664_cursor (n) returns ROWCOUNT, sum of a, sum of the lengths and sum of position * a after it fetched every row
create or replace function f28664_cursor(n int) return varchar as
  cursor cur(p int) is select a, s from t28664_n where a <= p order by a;
  x int;
  y varchar(300);
  sm bigint := 0;
  ln bigint := 0;
  wsm bigint := 0;
  rc int;
begin
  open cur(n);
  loop
    fetch cur into x, y;
    exit when cur%notfound;
    sm := sm + x;
    ln := ln + length(y);
    wsm := wsm + cur%rowcount * x;
  end loop;
  rc := cur%rowcount;
  close cur;
  return rc || ',' || sm || ',' || ln || ',' || wsm;
end;

create or replace function f28664_into(n int) return varchar as
  c int;
  sm bigint;
begin
  select count(*), nvl(sum(a), 0) into c, sm from t28664_n where a <= n;
  return c || ',' || sm;
end;

create or replace function f28664_into_w(k int) return varchar as
  v varchar(30000);
begin
  select s into v from t28664_w where a = k;
  return length(v) || ':' || substr(v, 1, 1) || ':' || substr(v, 20000, 1);
exception
  when no_data_found then
    return 'no_data_found';
end;

create or replace function f28664_into_many(n int) return varchar as
  x int;
begin
  select a into x from t28664_n where a <= n order by a;
  return 'one row: ' || x;
exception
  when too_many_rows then
    return 'too_many_rows';
end;

create or replace function f28664_dyn_into(n int) return varchar as
  c int;
  sm bigint;
begin
  execute immediate 'select count(*), nvl(sum(a), 0) from t28664_n where a <= ?' into c, sm using n;
  return c || ',' || sm;
end;

-- f28664_dyn_loop (n) returns the same values as f28664_loop (n) through a dynamic SELECT
create or replace function f28664_dyn_loop(n int) return varchar as
  rc sys_refcursor;
  x int;
  y varchar(300);
  c int := 0;
  sm bigint := 0;
  ln bigint := 0;
  wsm bigint := 0;
  dsm bigint := 0;
begin
  open rc for 'select a, s from t28664_n where a <= ? order by a' using n;
  loop
    fetch rc into x, y;
    exit when rc%notfound;
    c := c + 1;
    sm := sm + x;
    ln := ln + length(y);
    wsm := wsm + c * x;
    dsm := dsm + cast(substr(y, 191, 10) as bigint);
  end loop;
  close rc;
  return c || ',' || sm || ',' || ln || ',' || wsm || ',' || dsm;
end;

-- f28664_dyn_w returns the same values as f28664_loop_w through a dynamic SELECT
create or replace function f28664_dyn_w return varchar as
  rc sys_refcursor;
  x int;
  y varchar(30000);
  v varchar := '';
begin
  open rc for 'select a, s from t28664_w order by a';
  loop
    fetch rc into x, y;
    exit when rc%notfound;
    v := v || x || ':' || length(y) || ':' || substr(y, 1, 1) || ':' || substr(y, 20000, 1) || ' ';
  end loop;
  close rc;
  return v;
end;

evaluate 'Case 1: a cursor FOR loop reads no row, one page, and many pages of rows; result = the values of the client SELECT before each call';
select count(*), nvl(sum(a), 0), nvl(sum(length(s)), 0), nvl(sum(cast(a as bigint) * a), 0), nvl(sum(cast(substr(s, 191, 10) as bigint)), 0) from t28664_n where a <= 0;
select f28664_loop(0);
select count(*), sum(a), sum(length(s)), sum(cast(a as bigint) * a), sum(cast(substr(s, 191, 10) as bigint)) from t28664_n where a <= 10;
select f28664_loop(10);
select count(*), sum(a), sum(length(s)), sum(cast(a as bigint) * a), sum(cast(substr(s, 191, 10) as bigint)) from t28664_n;
select f28664_loop(3000);

evaluate 'Case 2: a cursor FOR loop reads rows larger than a page; result = the rows of the client SELECT before the call';
select a, length(s), substr(s, 1, 1), substr(s, 20000, 1) from t28664_w order by a;
select f28664_loop_w();

evaluate 'Case 3: an explicit cursor reads with OPEN, FETCH and CLOSE; result = the values of Case 1 without the decoded sum';
select f28664_cursor(0);
select f28664_cursor(10);
select f28664_cursor(3000);

evaluate 'Case 4: SELECT INTO reads one row, raises NO_DATA_FOUND for no row and TOO_MANY_ROWS for many rows';
select f28664_into(0);
select f28664_into(3000);
select f28664_into_w(2);
select f28664_into_w(9);
select f28664_into_many(1);
select f28664_into_many(3000);

evaluate 'Case 5: dynamic SQL reads with EXECUTE IMMEDIATE INTO and with OPEN FOR; result = the values of Case 1 and Case 2';
select f28664_dyn_into(0);
select f28664_dyn_into(3000);
select f28664_dyn_loop(0);
select f28664_dyn_loop(10);
select f28664_dyn_loop(3000);
select f28664_dyn_w();

evaluate 'Case 6: a routine called for each row of a client SELECT runs its own SELECT in each call';
select a, f28664_into(a * 1000), f28664_loop(a * 1000) from t28664_n where a <= 3 order by a;

evaluate 'Case 7: a routine reads the rows that its transaction inserted, and after ROLLBACK no longer';
autocommit off;
insert into t28664_n select 3000 + rownum, repeat('x', 190) || lpad(3000 + rownum, 10, '0') from db_class limit 5;
select count(*), sum(a), sum(length(s)), sum(cast(a as bigint) * a), sum(cast(substr(s, 191, 10) as bigint)) from t28664_n;
select f28664_loop(3005);
select f28664_dyn_loop(3005);
rollback;
select f28664_loop(3005);
select f28664_dyn_loop(3005);
autocommit on;

drop function f28664_loop, f28664_loop_w, f28664_cursor, f28664_into, f28664_into_w, f28664_into_many, f28664_dyn_into, f28664_dyn_loop, f28664_dyn_w;
drop table t28664_n, t28664_w;
