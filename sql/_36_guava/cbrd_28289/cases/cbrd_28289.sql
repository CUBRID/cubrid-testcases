/**
 *  This test case verifies CBRD-28289: Carry the digits of a fixed NUMERIC in its header as a float one does,
 *  so that ALTER widening a fixed NUMERIC column rewrites no row
 *
 *  A fixed NUMERIC now keeps the digits of its value in its header. ALTER from a fixed NUMERIC to a float one, and
 *  ALTER to a larger precision with the same scale, change only the schema, and the rows inserted before the ALTER
 *  stay as they were and are read in the current column type. Before the change both ALTERs rewrote every row.
 *  The altered tables of Case 1, 2, 3 and 7 have a twin created with the final column type and the same rows, and
 *  the two must print the same; Case 6, 8 and 9 check fixed results. ALTER of NUMERIC to NUMERIC with a scale change
 *  or a smaller precision is checked by the TCs of _22_type_numeric, and the indexes of an altered column by a later
 *  issue, so neither is repeated here.
 *  Case 4 and Case 5 check defects of NUMERIC conversion fixed with this issue.
 *
 *  Coverage:
 *    Case 1: rows kept by numeric(10,2) to numeric(12,2) give the same results as the twin
 *    Case 2: rows kept by numeric(12,2) to numeric read as float NUMERIC, same as the twin
 *    Case 3: UPDATE and DELETE of kept rows, then the same rows as the twin
 *    Case 4: a constant folded to NUMERIC and assigned by UPDATE is converted to the column type, also on a cached plan
 *    Case 5: a DOUBLE near 1e-252 converts to NUMERIC within the scale limit of 252
 *    Case 6: rows kept by two schema-only ALTERs, and kept rows rewritten by a later ALTER
 *    Case 7: kept rows of numeric(10,2) to numeric(12,2) take the same disk size as the rows inserted after the ALTER
 *    Case 8: kept rows sent to a narrower fixed NUMERIC fit when the value fits, and overflow when it does not
 *    Case 9: kept rows of a negative scale and of a scale equal to the precision read the same after each ALTER
 */

drop table if exists t_alt, t_alt_twin, t_flt, t_flt_twin, t_asg_num, t_asg_oth, t_asg_col, t_tiny, t_seq, t_rw, t_dsz, t_dsz_twin, t_dsz_w, t_rng, t_rng_n, t_neg;

evaluate 'Case 1: rows kept by numeric(10,2) to numeric(12,2) give the same results as the twin';
create table t_alt (id int primary key, a numeric(10,2), b numeric(10,2));
insert into t_alt values (1, 0, null);
insert into t_alt values (2, 1.25, 1.25);
insert into t_alt values (3, -99999999.99, 99999999.99);
insert into t_alt values (4, 2.55, -2.56);
insert into t_alt values (5, null, 0.01);
alter table t_alt modify a numeric(12,2);
alter table t_alt modify b numeric(12,2);
-- rows 6 and 7 are inserted after the ALTERs, row 6 with more digits than numeric(10,2) holds
insert into t_alt values (6, 9999999999.99, -1234567890.12);
insert into t_alt values (7, 1.25, 100);
-- the twin gets the same literals, not the rows read from t_alt
create table t_alt_twin (id int primary key, a numeric(12,2), b numeric(12,2));
insert into t_alt_twin values (1, 0, null);
insert into t_alt_twin values (2, 1.25, 1.25);
insert into t_alt_twin values (3, -99999999.99, 99999999.99);
insert into t_alt_twin values (4, 2.55, -2.56);
insert into t_alt_twin values (5, null, 0.01);
insert into t_alt_twin values (6, 9999999999.99, -1234567890.12);
insert into t_alt_twin values (7, 1.25, 100);
select id, a, b, typeof(a), typeof(b) from t_alt order by id;
select id, a, b, typeof(a), typeof(b) from t_alt_twin order by id;
select id, a + b, a * 2, b / 4, -a, abs(b), round(a, 1), cast(a as numeric), cast(b as varchar) from t_alt order by id;
select id, a + b, a * 2, b / 4, -a, abs(b), round(a, 1), cast(a as numeric), cast(b as varchar) from t_alt_twin order by id;
select a, count(*), sum(b) from t_alt group by a order by a;
select a, count(*), sum(b) from t_alt_twin group by a order by a;
select x.id, y.id from t_alt x, t_alt_twin y where x.a = y.a and x.b = y.b order by x.id, y.id;

evaluate 'Case 2: rows kept by numeric(12,2) to numeric read as float NUMERIC, same as the twin';
create table t_flt (id int primary key, a numeric(12,2));
insert into t_flt values (1, 0);
insert into t_flt values (2, 1.50);
insert into t_flt values (3, -9999999999.99);
insert into t_flt values (4, null);
insert into t_flt values (5, 0.01);
alter table t_flt modify a numeric;
-- rows 6 to 8 are inserted after the ALTER, as float NUMERIC values
insert into t_flt values (6, 1.5);
insert into t_flt values (7, 1234567890123456789012345678901234567890);
insert into t_flt values (8, 1e-100);
create table t_flt_twin (id int primary key, a numeric);
insert into t_flt_twin values (1, 0);
insert into t_flt_twin values (2, 1.50);
insert into t_flt_twin values (3, -9999999999.99);
insert into t_flt_twin values (4, null);
insert into t_flt_twin values (5, 0.01);
insert into t_flt_twin values (6, 1.5);
insert into t_flt_twin values (7, 1234567890123456789012345678901234567890);
insert into t_flt_twin values (8, 1e-100);
select id, a, typeof(a) from t_flt order by id;
select id, a, typeof(a) from t_flt_twin order by id;
-- rows 7 and 8 are left out: the 40 digit value overflows numeric(38,2), and 1e-100 squared prints 200 fraction digits
select id, a + 1, a * a, cast(a as numeric(38,2)), cast(a as double) from t_flt where id < 7 order by id;
select id, a + 1, a * a, cast(a as numeric(38,2)), cast(a as double) from t_flt_twin where id < 7 order by id;
select a, count(*) from t_flt group by a order by a;
select a, count(*) from t_flt_twin group by a order by a;

evaluate 'Case 3: UPDATE and DELETE of kept rows, then the same rows as the twin';
update t_alt set a = a + 1 where id in (2, 3);
update t_alt_twin set a = a + 1 where id in (2, 3);
delete from t_alt where id = 4;
delete from t_alt_twin where id = 4;
update t_flt set a = a * 10 where id = 2;
update t_flt_twin set a = a * 10 where id = 2;
select id, a, b from t_alt order by id;
select id, a, b from t_alt_twin order by id;
select id, a from t_flt order by id;
select id, a from t_flt_twin order by id;

evaluate 'Case 4: a constant folded to NUMERIC and assigned by UPDATE is converted to the column type, also on a cached plan';
-- 1.2 + 0 is folded to a float NUMERIC constant and becomes an auto parameter of the column type.
-- An UPDATE that differs only in its constants reuses the cached plan of the one before it.
create table t_asg_num (id int, b numeric(10,2));
insert into t_asg_num values (1, 0);
update t_asg_num set b = 1.2 + 0 where id = 1;
select id, b, typeof(b) from t_asg_num;
update t_asg_num set b = 3.456 + 0 where id = 1;
select id, b, typeof(b) from t_asg_num;
create table t_asg_oth (id int, i int, d double, v varchar(20));
insert into t_asg_oth values (1, 0, 0, '');
update t_asg_oth set i = 1.5 + 0, d = 1.2 + 0, v = 0.5 + 0 where id = 1;
select id, i, d, v from t_asg_oth;
update t_asg_oth set i = 2.5 + 0, d = 7.25 + 0, v = 12.75 + 0 where id = 1;
select id, i, d, v from t_asg_oth;
update t_asg_oth set i = -3.5 + 0, d = -0.125 + 0, v = -1.5 + 0 where id = 1;
select id, i, d, v from t_asg_oth;
-- a collection folded the same way keeps its collection type on the cached plan
create table t_asg_col (id int, st set(int), sq sequence(int));
insert into t_asg_col values (1, {}, {});
update t_asg_col set st = {1,2} + {3}, sq = {1,2} + {3} where id = 1;
select id, st, sq from t_asg_col;
update t_asg_col set st = {4,5} + {6}, sq = {4,5} + {6} where id = 1;
select id, st, sq from t_asg_col;
-- the next UPDATE fails on purpose with no row to update: the folded constant overflows numeric(10,2), as a literal does
update t_asg_num set b = 123456789012.3 + 0 where id = 999;

evaluate 'Case 5: a DOUBLE near 1e-252 converts to NUMERIC within the scale limit of 252';
create table t_tiny (id int, d double);
insert into t_tiny values (1, 1.2345678901234567e-252);
insert into t_tiny values (2, 1.2345678901234567e-240);
insert into t_tiny values (3, -1.2345678901234567e-240);
select id, cast(d as numeric(10,2)) from t_tiny order by id;
select id, cast(d as numeric) from t_tiny order by id;

evaluate 'Case 6: rows kept by two schema-only ALTERs, and kept rows rewritten by a later ALTER';
create table t_seq (id int primary key, a numeric(10,2));
insert into t_seq values (1, 12345678.91), (2, -0.05), (3, null);
alter table t_seq modify a numeric(12,2);
insert into t_seq values (4, 1234567890.12);
alter table t_seq modify a numeric;
insert into t_seq values (5, 1.5);
select id, a, typeof(a) from t_seq order by id;
create table t_rw (id int primary key, a numeric(10,2));
insert into t_rw values (1, 12345678.91), (2, -0.05), (3, null);
alter table t_rw modify a numeric(12,2);
insert into t_rw values (4, 1234567890.12);
-- a scale change rewrites the rows, the ones kept by the ALTER before it included
alter table t_rw modify a numeric(13,3);
select id, a, typeof(a) from t_rw order by id;
-- the next ALTER fails on purpose: row 4 does not fit numeric(10,2), and the rows stay as they were
alter table t_rw modify a numeric(10,2);
select id, a, typeof(a) from t_rw order by id;

evaluate 'Case 7: kept rows of numeric(10,2) to numeric(12,2) take the same disk size as the rows inserted after the ALTER';
-- the disk size of a fixed NUMERIC now comes from the digits of its value, as a float one's does: 1 or 2 digits take
-- 4 bytes and 3 to 12 digits 8, so 1.00 and 2.55 (3 digits in 1 byte) take 8 bytes as 2.56 does, where develop gave 4
create table t_dsz (id int primary key, a numeric(10,2));
insert into t_dsz values (1, 0), (2, 0.99), (3, 1.00), (4, 2.55), (5, 2.56), (6, 99999999.99), (7, null);
alter table t_dsz modify a numeric(12,2);
insert into t_dsz values (11, 0), (12, 0.99), (13, 1.00), (14, 2.55), (15, 2.56), (16, 99999999.99), (17, null);
create table t_dsz_twin (id int primary key, a numeric(12,2));
insert into t_dsz_twin values (1, 0), (2, 0.99), (3, 1.00), (4, 2.55), (5, 2.56), (6, 99999999.99), (7, null);
select id, a, disk_size(a) from t_dsz order by id;
select id, a, disk_size(a) from t_dsz_twin order by id;
-- the digit boundaries of 13, 22 and 32 digits, where the size by the digits passes the size by the coefficient bytes
create table t_dsz_w (id int primary key, a numeric(36,2));
insert into t_dsz_w values (1, 9999999999.99), (2, 10000000000.00), (3, 10995116277.75), (4, 10995116277.76),
  (5, 9999999999999999999.99), (6, 10000000000000000000.00), (7, 47223664828696452136.95),
  (8, 47223664828696452136.96), (9, 99999999999999999999999999999.99), (10, 100000000000000000000000000000.00),
  (11, 202824096036516704239472512860.15), (12, 202824096036516704239472512860.16);
alter table t_dsz_w modify a numeric(38,2);
select id, a, disk_size(a) from t_dsz_w order by id;

evaluate 'Case 8: kept rows sent to a narrower fixed NUMERIC fit when the value fits, and overflow when it does not';
create table t_rng (id int primary key, a numeric(10,2));
insert into t_rng values (1, 1.25), (2, 0), (3, -9.99), (4, null), (5, 12345678.91);
alter table t_rng modify a numeric(20,2);
create table t_rng_n (id int, a numeric(3,2));
insert into t_rng_n select id, a from t_rng where id < 5;
select id, a from t_rng_n order by id, a;
-- the next INSERT fails on purpose: 12345678.91 does not fit numeric(3,2)
insert into t_rng_n select id, a from t_rng where id = 5;
select id, cast(a as numeric(3,2)) from t_rng where id < 5 order by id;
-- the next SELECT fails on purpose: 12345678.91 does not fit numeric(9,2)
select id, cast(a as numeric(9,2)) from t_rng where id = 5;
select id, cast(a as numeric(10,2)), cast(a as numeric(12,4)), cast(a as int), cast(a as bigint) from t_rng order by id;
-- the kept rows of numeric(20,2) to a smaller scale: the digits are counted again only when the rounding carries
select id, cast(a as numeric(2,1)) from t_rng where id in (1, 2) order by id;
select id, cast(a as numeric(3,1)) from t_rng where id = 3;
select id, cast(a as numeric(9,1)) from t_rng where id = 5;
-- the next SELECT fails on purpose: -9.99 rounds to -10.0, which does not fit numeric(2,1)
select id, cast(a as numeric(2,1)) from t_rng where id = 3;
alter table t_rng modify a numeric;
insert into t_rng_n select id, a from t_rng where id = 3;
-- the next INSERT fails on purpose, also after the ALTER to float NUMERIC
insert into t_rng_n select id, a from t_rng where id = 5;
select id, a from t_rng_n order by id, a;

evaluate 'Case 9: kept rows of a negative scale and of a scale equal to the precision read the same after each ALTER';
create table t_neg (id int primary key, a numeric(5,-3), b numeric(2,2));
insert into t_neg values (1, 12345000, 0.99), (2, -1000, -0.01), (3, 0, 0), (4, null, null);
alter table t_neg modify a numeric(8,-3);
alter table t_neg modify b numeric(5,2);
insert into t_neg values (5, 12345678000, 999.99);
select id, a, b, typeof(a), typeof(b) from t_neg order by id;
select id, a + 1, b * 100 from t_neg order by id;
select a, count(*) from t_neg group by a order by a;
alter table t_neg modify a numeric;
alter table t_neg modify b numeric;
select id, a, b, typeof(a), typeof(b) from t_neg order by id;
select id, a * b from t_neg order by id;
select a, count(*) from t_neg group by a order by a;

drop table t_alt, t_alt_twin, t_flt, t_flt_twin, t_asg_num, t_asg_oth, t_asg_col, t_tiny, t_seq, t_rw, t_dsz, t_dsz_twin, t_dsz_w, t_rng, t_rng_n, t_neg;
