/**
 *  This test case verifies CBRD-29150: an index scan with NULL and host variables in an IN list fails on a NUMERIC key
 *
 *  Before the fix, the type check of an IN list counted a NULL element as a type of the list. A list of NULLs
 *  and host variables then got a cast with no precision, NUMERIC(0,0), and each host variable took it as its
 *  expected domain. On a multi-column index, the search key kept that domain, the B-tree read the key value
 *  as NULL, and the key comparison had no result: a debug build failed an assertion in btree_search_leaf_page,
 *  and a release build failed the query. A BIT key failed an assertion on the codeset of the cast.
 *  The fix leaves NULL elements out of the type of the list, so a list of NULLs and host variables is typed as
 *  a list of host variables alone. The type of a list also has the precision and scale of its literals and
 *  columns only, so the fix leaves a host variable, or an expression over one, out of the cast to that type:
 *  before it, the bound value was rounded to the digits of the other elements (Cases 12 to 15).
 *  Each prepared query is followed by its twin with literals, so the two results must match.
 *
 *  Coverage:
 *    Case 1:  NUMERIC(19,10) first key column - IN (NULL, host variable) with a value in the table finds its row
 *    Case 2:  NUMERIC(19,10) first key column - a BIGINT value out of the key range finds no row
 *    Case 3:  NUMERIC(5,2) and NUMERIC(38,0) first key columns - IN (NULL, host variable) finds the row
 *    Case 4:  several NULLs and host variables - only the last host variable matches a row
 *    Case 5:  NUMERIC as the second column of the index - IN (NULL, host variable) after an equality on the first
 *    Case 6:  NUMERIC as a descending first column of the index - IN (NULL, host variable) finds the row
 *    Case 7:  BIT(8) first key column - IN (NULL, host variable) finds the row
 *    Case 8:  IN (NULL, host variable) in a subquery of a quantified comparison - the outer rows above the subquery value
 *    Case 9:  IN (NULL, host variable) with a value bound by the driver - the row of the value
 *    Case 10: = ANY over a set of NULL and a host variable - the row of the value
 *    Case 11: NULL, a literal and a host variable in one list - the rows of both values, NUMERIC and CHAR keys
 *    Case 12: NULL, an integer literal and a host variable or an expression over one - the bound value keeps its digits
 *    Case 13: NULL and an expression over a host variable on an INT column - no row equals a value with a fraction
 *    Case 14: an ENUM column and a host variable in one list - the bound value keeps its digits
 *    Case 15: NULL and an expression over a host variable on a partitioned table - the rows of every partition
 */

drop table if exists t29150_num, t29150_p5, t29150_p38, t29150_second, t29150_desc, t29150_bit, t29150_outer, t29150_char, t29150_mix, t29150_part;

create table t29150_num (c0 numeric(19, 10), c1 varchar, c2 int, primary key (c0, c1, c2));
insert into t29150_num values (1.5, 'a', 10), (-2.25, 'b', 20), (3.125, 'c', 30);

evaluate 'Case 1: NUMERIC(19,10) first key column - IN (NULL, ?) with a value in the table finds its row';
prepare q1 from 'select c1 from t29150_num where c0 in (null, ?) order by 1';
execute q1 using 1.5;
execute q1 using -2.25;
select c1 from t29150_num where c0 in (null, 1.5) order by 1;
select c1 from t29150_num where c0 in (null, -2.25) order by 1;

evaluate 'Case 2: NUMERIC(19,10) first key column - a BIGINT value out of the key range finds no row';
set @v29150 = cast(-1534613118 as bigint);
execute q1 using @v29150;
select c1 from t29150_num where c0 in (null, -1534613118) order by 1;
deallocate prepare q1;

evaluate 'Case 3: NUMERIC(5,2) and NUMERIC(38,0) first key columns - IN (NULL, ?) finds the row';
create table t29150_p5 (c0 numeric(5, 2), c1 varchar, primary key (c0, c1));
insert into t29150_p5 values (1.5, 'a'), (-2.25, 'b');
create table t29150_p38 (c0 numeric(38, 0), c1 varchar, primary key (c0, c1));
insert into t29150_p38 values (12345678901234567890123456789012345678, 'a'), (-15, 'b');
prepare q3 from 'select c1 from t29150_p5 where c0 in (null, ?) order by 1';
execute q3 using -2.25;
select c1 from t29150_p5 where c0 in (null, -2.25) order by 1;
deallocate prepare q3;
prepare q3 from 'select c1 from t29150_p38 where c0 in (null, ?) order by 1';
execute q3 using 12345678901234567890123456789012345678;
select c1 from t29150_p38 where c0 in (null, 12345678901234567890123456789012345678) order by 1;
deallocate prepare q3;

evaluate 'Case 4: several NULLs and host variables - only the last host variable matches a row';
prepare q4 from 'select c1 from t29150_num where c0 in (null, ?, null, ?) order by 1';
execute q4 using 7.75, 3.125;
select c1 from t29150_num where c0 in (null, 7.75, null, 3.125) order by 1;
deallocate prepare q4;
prepare q4 from 'select c1 from t29150_num where c0 in (?, null, ?) order by 1';
execute q4 using 7.75, -2.25;
select c1 from t29150_num where c0 in (7.75, null, -2.25) order by 1;
deallocate prepare q4;

evaluate 'Case 5: NUMERIC as the second column of the index - IN (NULL, ?) after an equality on the first';
create table t29150_second (k int, c0 numeric(19, 10), c1 varchar, primary key (k, c0));
insert into t29150_second values (1, 1.5, 'a'), (1, -2.25, 'b'), (2, 1.5, 'c');
prepare q5 from 'select c1 from t29150_second where k = 1 and c0 in (null, ?) order by 1';
execute q5 using 1.5;
select c1 from t29150_second where k = 1 and c0 in (null, 1.5) order by 1;
deallocate prepare q5;

evaluate 'Case 6: NUMERIC as a descending first column of the index - IN (NULL, ?) finds the row';
create table t29150_desc (c0 numeric(19, 10), c1 varchar);
create index i29150_desc on t29150_desc (c0 desc, c1);
insert into t29150_desc values (1.5, 'a'), (-2.25, 'b');
prepare q6 from 'select c1 from t29150_desc where c0 in (null, ?) order by 1';
execute q6 using -2.25;
select c1 from t29150_desc where c0 in (null, -2.25) order by 1;
deallocate prepare q6;

evaluate 'Case 7: BIT(8) first key column - IN (NULL, ?) finds the row';
create table t29150_bit (c0 bit(8), c1 varchar, primary key (c0, c1));
insert into t29150_bit values (X'0f', 'a'), (X'f0', 'b');
prepare q7 from 'select c1 from t29150_bit where c0 in (null, ?) order by 1';
execute q7 using X'f0';
select c1 from t29150_bit where c0 in (null, X'f0') order by 1;
deallocate prepare q7;

evaluate 'Case 8: IN (NULL, ?) in a subquery of a quantified comparison - the outer rows above the subquery value';
create table t29150_outer (n int);
insert into t29150_outer values (5), (15), (25);
prepare q8 from 'select n from t29150_outer where n >= any (select c2 from t29150_num where c0 in (null, ?)) order by 1';
execute q8 using 1.5;
select n from t29150_outer where n >= any (select c2 from t29150_num where c0 in (null, 1.5)) order by 1;
deallocate prepare q8;

evaluate 'Case 9: IN (NULL, ?) with a value bound by the driver - the row of the value';
$numeric, $3.125
select c1 from t29150_num where c0 in (null, ?) order by 1;
select c1 from t29150_num where c0 in (null, 3.125) order by 1;

evaluate 'Case 10: = ANY over a set of NULL and a host variable - the row of the value';
prepare q10 from 'select c1 from t29150_num where c0 = any {null, ?} order by 1';
execute q10 using -2.25;
select c1 from t29150_num where c0 = any {null, -2.25} order by 1;
deallocate prepare q10;

evaluate 'Case 11: NULL, a literal and a host variable in one list - the rows of both values, NUMERIC and CHAR keys';
prepare q11 from 'select c1 from t29150_num where c0 in (null, ?, 1.5) order by 1';
execute q11 using 3.125;
select c1 from t29150_num where c0 in (null, 3.125, 1.5) order by 1;
deallocate prepare q11;
create table t29150_char (c0 char(5), c1 varchar, primary key (c0, c1));
insert into t29150_char values ('abc', 'a'), ('abcde', 'b'), ('xyz', 'c');
prepare q11 from 'select c1 from t29150_char where c0 in (null, ?, ''abc'') order by 1';
execute q11 using 'abcde';
select c1 from t29150_char where c0 in (null, 'abcde', 'abc') order by 1;
deallocate prepare q11;

evaluate 'Case 12: NULL, an integer literal and ? or an expression over ? - the bound value keeps its digits';
create table t29150_mix (c0 numeric(13, 5), i int, e enum('a', 'b'));
insert into t29150_mix values (27.5, 1, 'a'), (3, 2, 'b'), (1, 3, 'a');
prepare q12 from 'select c0 from t29150_mix where c0 in (null, 1, ?) order by 1';
execute q12 using 27.5;
select c0 from t29150_mix where c0 in (null, 1, 27.5) order by 1;
deallocate prepare q12;
prepare q12 from 'select c0 from t29150_mix where c0 in (null, 1, c0 + ?) order by 1';
execute q12 using 0;
select c0 from t29150_mix where c0 in (null, 1, c0 + 0) order by 1;
deallocate prepare q12;

evaluate 'Case 13: NULL and an expression over ? on an INT column - no row equals a value with a fraction';
prepare q13 from 'select i from t29150_mix where i in (null, i + ?) order by 1';
execute q13 using 0.4;
select i from t29150_mix where i in (null, i + 0.4) order by 1;
deallocate prepare q13;
prepare q13 from 'select i from t29150_mix where i = any {null, i + ?} order by 1';
execute q13 using 0.4;
select i from t29150_mix where i = any {null, i + 0.4} order by 1;
deallocate prepare q13;

-- an ENUM column compares with a number by its index: 1 for a, 2 for b
evaluate 'Case 14: an ENUM column and ? in one list - the bound value keeps its digits';
prepare q14 from 'select c0 from t29150_mix where c0 in (e, ?) order by 1';
execute q14 using 27.5;
select c0 from t29150_mix where c0 in (e, 27.5) order by 1;
deallocate prepare q14;
prepare q14 from 'select c0 from t29150_mix where c0 in (e, c0 + ?) order by 1';
execute q14 using 0;
select c0 from t29150_mix where c0 in (e, c0 + 0) order by 1;
deallocate prepare q14;
prepare q14 from 'select i from t29150_mix where i in (e, ?) order by 1';
execute q14 using 3.4;
select i from t29150_mix where i in (e, 3.4) order by 1;
deallocate prepare q14;

evaluate 'Case 15: NULL and an expression over ? on a partitioned table - the rows of every partition';
create table t29150_part (k int, c0 numeric(13, 5)) partition by range (k) (partition p0 values less than (0), partition p1 values less than maxvalue);
insert into t29150_part values (-1, 27.5), (1, 3);
prepare q15 from 'select k, c0 from t29150_part where c0 in (null, c0 + ?) order by 1';
execute q15 using 0;
select k, c0 from t29150_part where c0 in (null, c0 + 0) order by 1;
deallocate prepare q15;

drop variable @v29150;
drop table t29150_num, t29150_p5, t29150_p38, t29150_second, t29150_desc, t29150_bit, t29150_outer, t29150_char, t29150_mix, t29150_part;
