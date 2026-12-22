/**
 *  This test case verifies CBRD-29212: the client evaluator cannot compute LEAST, GREATEST, BIT_LENGTH and
 *  OCTET_LENGTH over a session variable.
 *
 *  The four functions are late-bind operators. With a session or host variable argument, type checking leaves
 *  the result type to the values, and the client evaluator (SET of a session variable, VALUES of
 *  INSERT_EXECUTION_MODE(0), an INSERT into a table with a trigger) got the variable domain. LEAST and GREATEST
 *  failed to cast the chosen value to it with "Cannot coerce ... to type uncertain", and BIT_LENGTH and
 *  OCTET_LENGTH read the type of the argument node, not of its value, and failed with "Cannot evaluate".
 *  The fix compares the LEAST and GREATEST values as they are and casts the one picked to the common domain
 *  of the values, a number to a string included, and takes the type of the value for BIT_LENGTH and
 *  OCTET_LENGTH, measuring a value that is not a string as VARCHAR, as the server does. Each case prints the
 *  value computed by the client and the same expression computed by the server (SELECT), which must match.
 *
 *  Coverage:
 *    Case 1: LEAST and GREATEST of two INTEGER and of two string session variables in SET (the reported queries)
 *    Case 2: LEAST and GREATEST of session variables of different types take their common type
 *    Case 2-1: a number and a numeric string, and strings of different collations, pick the server's value
 *    Case 3: three arguments, a literal argument and a NULL session variable
 *    Case 4: BIT_LENGTH and OCTET_LENGTH of string session variables in SET (the reported queries)
 *    Case 5: BIT_LENGTH and OCTET_LENGTH of number and NULL session variables
 *    Case 6: INSERT_EXECUTION_MODE(0) and an INSERT into a table with a trigger, compared with INSERT ... SELECT
 *    Case 7: host variables in VALUES of INSERT_EXECUTION_MODE(0)
 */
drop table if exists t_ins, t_trg, t_trg_log;
create table t_ins (k int, a varchar(20));
create table t_trg (k int, a varchar(20));
create table t_trg_log (k int, a varchar(20));
create trigger t_trg_tr after insert on t_trg execute insert into t_trg_log values (obj.k, obj.a);


evaluate 'Case 1: LEAST and GREATEST of two INTEGER and of two string session variables in SET';
set @i = 3;
set @j = 5;
set @s = 'b';
set @t = 'a';
set @r = least(@i, @j);
select @r, typeof(@r) from db_root;
set @r = greatest(@i, @j);
select @r, typeof(@r) from db_root;
set @r = least(@s, @t);
select @r, typeof(@r) from db_root;
set @r = greatest(@s, @t);
select @r, typeof(@r) from db_root;
-- the same expressions computed by the server
select least(@i, @j), greatest(@i, @j), least(@s, @t), greatest(@s, @t) from db_root;


evaluate 'Case 2: LEAST and GREATEST of session variables of different types take their common type';
set @i = 3;
set @big = 100;
set @s = 'b';
set @u = 'abc';
set @n = 1.5;
set @m = 2.25;
set @d = 10.0e0;
set @r = least(@i, @s);
select @r, typeof(@r) from db_root;
set @r = least(@big, @s);
select @r, typeof(@r) from db_root;
set @r = greatest(@i, @u);
select @r, typeof(@r) from db_root;
set @r = least(@n, @m);
select @r, typeof(@r) from db_root;
set @r = greatest(@n, @m);
select @r, typeof(@r) from db_root;
set @r = least(@i, @n);
select @r, typeof(@r) from db_root;
set @r = greatest(@i, @d);
select @r, typeof(@r) from db_root;
set @r = least(@n, @s);
select @r, typeof(@r) from db_root;
-- the same expressions computed by the server
select least(@i, @s), typeof(least(@i, @s)), least(@big, @s), greatest(@i, @u) from db_root;
select least(@n, @m), greatest(@n, @m), least(@i, @n), typeof(least(@i, @n)) from db_root;
select greatest(@i, @d), typeof(greatest(@i, @d)), least(@n, @s), typeof(least(@n, @s)) from db_root;


evaluate 'Case 2-1: a number and a numeric string, and strings of different collations, pick the server value';
set @w = 2;
set @x = '10';
set @k = 9;
set @y = '10.0';
set @e = 9.5e0;
set @c1 = _utf8'a' collate utf8_en_ci;
set @c2 = _utf8'B' collate utf8_bin;
-- the values are compared as they are, then the one picked is cast to the common type
set @r = least(@w, @x);
select @r, typeof(@r) from db_root;
set @r = greatest(@w, @x);
select @r, typeof(@r) from db_root;
set @r = least(@x, @w);
select @r from db_root;
set @r = greatest(@x, @w);
select @r from db_root;
set @r = least(@k, @y);
select @r, typeof(@r) from db_root;
set @r = least(@e, @x);
select @r, typeof(@r) from db_root;
set @r = greatest(@x, @w, @k);
select @r from db_root;
set @r = greatest(@c2, @c1);
select @r from db_root;
set @r = least(@c2, @c1);
select @r from db_root;
-- the same expressions computed by the server
select least(@w, @x), greatest(@w, @x), least(@x, @w), greatest(@x, @w) from db_root;
select least(@k, @y), typeof(least(@k, @y)), least(@e, @x), typeof(least(@e, @x)), greatest(@x, @w, @k) from db_root;
select greatest(@c2, @c1), least(@c2, @c1) from db_root;


evaluate 'Case 3: three arguments, a literal argument and a NULL session variable';
set @i = 3;
set @j = 5;
set @s = 'b';
set @z = null;
set @r = least(@i, @j, 4);
select @r, typeof(@r) from db_root;
set @r = greatest(@i, 7);
select @r, typeof(@r) from db_root;
set @r = least(@s, 'aa');
select @r, typeof(@r) from db_root;
set @r = least(@i, @z);
select @r is null from db_root;
set @r = greatest(@z, @s);
select @r is null from db_root;
-- the same expressions computed by the server
select least(@i, @j, 4), greatest(@i, 7), least(@s, 'aa'), least(@i, @z) is null, greatest(@z, @s) is null from db_root;


evaluate 'Case 4: BIT_LENGTH and OCTET_LENGTH of string session variables in SET';
set @s = 'b';
set @u = 'abc';
set @r = bit_length(@s);
select @r, typeof(@r) from db_root;
set @r = octet_length(@s);
select @r, typeof(@r) from db_root;
set @r = bit_length(@u);
select @r from db_root;
set @r = octet_length(@u);
select @r from db_root;
-- the same expressions computed by the server
select bit_length(@s), octet_length(@s), bit_length(@u), octet_length(@u) from db_root;


evaluate 'Case 5: BIT_LENGTH and OCTET_LENGTH of number and NULL session variables';
-- a number is measured as its VARCHAR form, as the server does
set @big = 100;
set @n = 1.5;
set @z = null;
set @r = bit_length(@big);
select @r from db_root;
set @r = octet_length(@n);
select @r from db_root;
set @r = bit_length(@z);
select @r is null from db_root;
set @r = octet_length(@z);
select @r is null from db_root;
-- the same expressions computed by the server
select bit_length(@big), octet_length(@n), bit_length(@z) is null, octet_length(@z) is null from db_root;


evaluate 'Case 6: INSERT_EXECUTION_MODE(0) and an INSERT into a table with a trigger, compared with INSERT ... SELECT';
set @i = 3;
set @j = 5;
set @s = 'b';
set @t = 'a';
set @u = 'abc';
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (1, least(@i, @j));
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (2, greatest(@s, @t));
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (3, least(@i, @s));
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (4, bit_length(@s));
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (5, octet_length(@u));
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (6, least(@w, @x));
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (7, greatest(@c2, @c1));
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (8, least(@e, @x));
-- the same rows inserted by the server: row 100 + k holds the value of row k
insert into t_ins select 101, least(@i, @j) from db_root;
insert into t_ins select 102, greatest(@s, @t) from db_root;
insert into t_ins select 103, least(@i, @s) from db_root;
insert into t_ins select 104, bit_length(@s) from db_root;
insert into t_ins select 105, octet_length(@u) from db_root;
insert into t_ins select 106, least(@w, @x) from db_root;
insert into t_ins select 107, greatest(@c2, @c1) from db_root;
insert into t_ins select 108, least(@e, @x) from db_root;
select k, a from t_ins order by k;
insert into t_trg values (1, greatest(@i, @j));
insert into t_trg values (2, least(@s, @t));
insert into t_trg values (3, bit_length(@u));
insert into t_trg values (4, octet_length(@s));
insert into t_trg values (5, greatest(@w, @x));
insert into t_trg values (6, greatest(@c2, @c1));
insert into t_trg values (7, least(@e, @x));
select k, a from t_trg order by k;
select k, a from t_trg_log order by k;
-- the same expressions computed by the server, in the order of k
select greatest(@i, @j), least(@s, @t), bit_length(@u), octet_length(@s) from db_root;
select greatest(@w, @x), greatest(@c2, @c1), least(@e, @x) from db_root;


evaluate 'Case 7: host variables in VALUES of INSERT_EXECUTION_MODE(0)';
prepare st from 'insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (?, least(?, ?))';
execute st using 11, 3, 5;
execute st using 12, 'b', 'a';
execute st using 13, 3, 'b';
execute st using 16, 2, '10';
deallocate prepare st;
prepare st from 'insert /*+ INSERT_EXECUTION_MODE(0) */ into t_ins values (?, octet_length(?))';
execute st using 14, 'abc';
execute st using 15, 1.5;
deallocate prepare st;
select k, a from t_ins where k between 11 and 20 order by k;
-- the same expressions computed by the server
prepare st from 'select least(?, ?), least(?, ?), least(?, ?), octet_length(?), octet_length(?), least(?, ?) from db_root';
execute st using 3, 5, 'b', 'a', 3, 'b', 'abc', 1.5, 2, '10';
deallocate prepare st;


drop trigger t_trg_tr;
drop table t_ins, t_trg, t_trg_log;
drop variable @i, @j, @s, @t, @u, @big, @n, @m, @d, @z, @r, @w, @x, @k, @y, @e, @c1, @c2;
