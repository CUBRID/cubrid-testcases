/**
 *  This test case verifies CBRD-28148: TO_CHAR over a session variable computed by the client evaluator.
 *
 *  A session variable has no type at compile time, so TO_CHAR over it has no data type either. The client
 *  evaluator (SET of a session variable, VALUES of INSERT_EXECUTION_MODE(0), an INSERT into a table with a
 *  trigger) computed it in the variable domain, whose codeset is not that of a string value. A debug client aborted in
 *  intl_char_count when the value was used as a string, a release client read it as zero characters (an
 *  INSERT stored an empty string), and a string or date argument failed with "Cannot evaluate".
 *  A host variable is computed in the same way, and it is the form that passes a date value itself.
 *  The fix computes it in VARCHAR, as the server does, so each case gives the same value as SELECT.
 *
 *  Coverage:
 *    Case 1: SET @r = TO_CHAR(@i) and the value of @r as a string (length, charset, comparison)
 *    Case 2: TO_CHAR(@i) in a condition of SET (the reported query)
 *    Case 3: a format argument and other number types
 *    Case 4: @r with a column in concatenation, + and comparison
 *    Case 5: INSERT_EXECUTION_MODE(0) and an INSERT into a table with a trigger
 *    Case 6: string and date arguments (a string argument keeps its collation, as SELECT does)
 *    Case 7: a NULL session variable and a literal argument (unchanged)
 *    Case 8: date, number and string host variables in VALUES of INSERT_EXECUTION_MODE(0)
 */
drop table if exists t_tbl, t_ins, t_trg, t_trg_log;
create table t_tbl (i int, v varchar(20));
insert into t_tbl values (1, '123455'), (2, '123457');
create table t_ins (k int, a varchar(10));
create table t_trg (a varchar(10));
create table t_trg_log (a varchar(10));
create trigger t_trg_tr before insert on t_trg execute insert into t_trg_log values (new.a);


evaluate 'Case 1: SET @r = TO_CHAR(@i) and the value of @r as a string';
set @i = 123456;
set @r = to_char(@i);
select @r, char_length(@r), length(@r), charset(@r) = charset('x'), collation(@r) = collation('x') from db_root;
select if(@r = '123456', 'eq', 'ne'), @r || 'x', upper(@r), substr(@r, 2, 3) from db_root;
-- the same expression computed by the server
select to_char(@i), char_length(to_char(@i)), charset(to_char(@i)) = charset('x') from db_root;


evaluate 'Case 2: TO_CHAR(@i) in a condition of SET (the reported query)';
set @i = 123456;
set @r = if(to_char(@i) = '12', 'eq', 'ne');
select @r from db_root;
set @r = if(to_char(@i) = '123456', 'eq', 'ne');
select @r from db_root;


evaluate 'Case 3: a format argument and other number types';
set @i = 123456;
set @r = to_char(@i, '999,999');
select @r, char_length(@r) from db_root;
set @n = 1.5;
set @r = to_char(@n);
select @r, char_length(@r) from db_root;
set @b = cast(9876543210 as bigint);
set @r = to_char(@b);
select @r, char_length(@r) from db_root;
set @s = cast(-12 as smallint);
set @r = to_char(@s);
select @r, char_length(@r) from db_root;


evaluate 'Case 4: @r with a column in concatenation, + and comparison';
set @i = 123456;
set @r = to_char(@i);
select i, v || @r, v + @r from t_tbl order by i;
select i from t_tbl where v < @r order by i;
select i from t_tbl where v > @r order by i;
select i + @r from t_tbl order by i;


evaluate 'Case 5: INSERT_EXECUTION_MODE(0) and an INSERT into a table with a trigger';
set @i = 123456;
insert into t_ins values (1, to_char(@i));
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (2, to_char(@i));
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (3, to_char(@i, '999,999'));
select k, a, char_length(a) from t_ins order by k;
insert into t_trg values (to_char(@i));
select a, char_length(a) from t_trg;
select a, char_length(a) from t_trg_log;


evaluate 'Case 6: string and date arguments';
set @s = 'abc';
set @r = to_char(@s);
select @r, char_length(@r), charset(@r) = charset('x') from db_root;
select to_char(@s) from db_root;
-- a string argument keeps its collation, as SELECT does
set @c = _utf8'a' collate utf8_en_ci;
set @r = to_char(@c);
select @r, collation(@r), collation(to_char(@c)) from db_root;
-- a session variable keeps a date as a string, so TO_CHAR returns the string as SELECT does
set @d = date'2026-01-01';
set @r = to_char(@d, 'YYYY');
select @r, char_length(@r) from db_root;
select to_char(@d, 'YYYY') from db_root;


evaluate 'Case 7: a NULL session variable and a literal argument (unchanged)';
set @z = null;
set @r = to_char(@z);
select @r is null from db_root;
set @r = to_char(123456);
select @r, char_length(@r), charset(@r) = charset('x') from db_root;


evaluate 'Case 8: date, number and string host variables in VALUES of INSERT_EXECUTION_MODE(0)';
prepare st from 'insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (?, to_char(?, ''YYYY''))';
execute st using 4, date'2026-01-01';
deallocate prepare st;
prepare st from 'insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (?, to_char(?))';
execute st using 5, 123456;
execute st using 6, 'abc';
deallocate prepare st;
select k, a, char_length(a), charset(a) = charset('x') from t_ins where k >= 4 order by k;
-- the same expressions computed by the server
prepare st from 'select to_char(?, ''YYYY''), to_char(?), to_char(?) from db_root';
execute st using date'2026-01-01', 123456, 'abc';
deallocate prepare st;


drop trigger t_trg_tr;
drop table t_tbl, t_ins, t_trg, t_trg_log;
drop variable @i, @r, @n, @b, @s, @c, @d, @z;
