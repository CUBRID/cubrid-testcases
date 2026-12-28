/**
 *  This test case verifies CBRD-27948: CASE/DECODE crashes the client or returns a too short result precision
 *
 *  A CASE with several branches is a chain of CASE nodes. When the result type of the chain is a type with
 *  a precision (NUMERIC, VARCHAR), the outer CASE cast the THEN value of each inner CASE node to that type
 *  and gave the node the type, but gave it the precision of the cast value only when the node already had
 *  one. Constant folding replaces a node whose condition is constant false with the rest of the chain,
 *  casting it to the type of the node, and read the missing precision. A THEN NULL branch after the
 *  constant-false branch made the client crash, and a VARCHAR(n) branch before a JSON branch got a result
 *  of n characters that a longer JSON value overflowed. Now the node always gets the precision.
 *
 *  t1 has one row whose k is a, so every branch that compares k with q is false and the result comes from ELSE,
 *  except in the last query of Case 4, where the branch that compares k with a matches, and in the last query
 *  of Case 7, where the THEN NULL branch matches.
 *
 *  Coverage:
 *    Case 1:  the reported simple CASE - NUMERIC result, constant-false WHEN, then THEN NULL
 *    Case 2:  searched CASE, simple CASE and DECODE with NUMERIC and SMALLINT, INTEGER, BIGINT branches
 *    Case 3:  VARCHAR result from CHAR, VARCHAR, BIT and ENUM with JSON branches, with no Data overflow
 *    Case 4:  THEN NULL before the constant-false branch, two constant-false branches, ELSE NULL, a column ELSE
 *    Case 5:  the result type and value are the same as when the condition is false only at run time
 *    Case 6:  forms that did not crash - no THEN NULL, no constant-false branch, INTEGER result
 *    Case 7:  more forms of the crash (from CBRD-27932) - a NUMERIC result from an integer literal out of the
 *             BIGINT range, the expression in WHERE, ORDER BY and INSERT ... SELECT, a nested CASE, and a
 *             simple CASE whose constant-false branch compares two integers
 */

drop table if exists t1, t_fold, t_nofold, t_ins;
create table t1 (k varchar (10), i int, si smallint, bi bigint, n numeric (10, 2),
  c char (5), v varchar (10), b bit (8), e enum ('a', 'b'), j json);
insert into t1 values ('a', 1, 1, 1, 1.25, 'a', 'a', X'AB', 'a', '{"a":1}');


evaluate 'Case 1: the reported simple CASE';
select case 'q' when c then 1.5 when 'z' then 1 when c then null else 2 end from (select 'a' as c from db_root) x;


evaluate 'Case 2: NUMERIC with SMALLINT, INTEGER and BIGINT branches';
select case when k = 'q' then n when 1 = 0 then si when k = 'q' then null else si end from t1;
select case when k = 'q' then n when 1 = 0 then i when k = 'q' then null else i end from t1;
select case when k = 'q' then n when 1 = 0 then bi when k = 'q' then null else bi end from t1;
select case 'q' when k then 1.5 when 'z' then 1 when k then null else 2 end from t1;
select decode ('q', k, 1.5, 'z', 1, k, null, 2) from t1;
select decode ('q', k, n, 'z', bi, k, null, bi) from t1;


evaluate 'Case 3: VARCHAR result from CHAR, VARCHAR, BIT and ENUM with JSON branches';
select case when k = 'q' then c when 1 = 0 then j when k = 'q' then null else j end from t1;
select case when k = 'q' then v when 1 = 0 then j when k = 'q' then null else j end from t1;
select case when k = 'q' then b when 1 = 0 then j when k = 'q' then null else j end from t1;
select case when k = 'q' then e when 1 = 0 then j when k = 'q' then null else j end from t1;
select decode ('q', k, v, 'z', j, k, null, j) from t1;


evaluate 'Case 4: THEN NULL before the constant-false branch, two constant-false branches, ELSE NULL, a column ELSE';
select case when k = 'q' then 1.5 when k = 'q' then null when 1 = 0 then 1 when k = 'q' then null else 2 end from t1;
select case when k = 'q' then 1.5 when 1 = 0 then null when 1 = 0 then 1 when k = 'q' then null else 2 end from t1;
select case when k = 'q' then 1.5 when 1 = 0 then 1 when 1 = 0 then 2 when k = 'q' then null else 3 end from t1;
select case when k = 'q' then 1.5 when 1 = 0 then 1 when k = 'q' then null else null end from t1;
select case when k = 'q' then 1.5 when 1 = 0 then 1 when k = 'q' then null else i end from t1;
select case when k = 'q' then 1.5 when k = 'a' then 1 when 1 = 0 then 1 when k = 'q' then null else 2 end from t1;


evaluate 'Case 5: the same result type and value as a condition that is false only at run time';
create table t_fold as
  select case when k = 'q' then n when 1 = 0 then i when k = 'q' then null else 2 end as r1,
         case when k = 'q' then v when 1 = 0 then j when k = 'q' then null else j end as r2
  from t1;
create table t_nofold as
  select case when k = 'q' then n when k = 'z' then i when k = 'q' then null else 2 end as r1,
         case when k = 'q' then v when k = 'z' then j when k = 'q' then null else j end as r2
  from t1;
select * from t_fold;
select * from t_nofold;
select attr_name, data_type, prec, scale from db_attribute where class_name = 't_fold' order by attr_name;
select attr_name, data_type, prec, scale from db_attribute where class_name = 't_nofold' order by attr_name;


evaluate 'Case 6: forms that did not crash';
select case when k = 'q' then 1.5 when 1 = 0 then 1 else 2 end from t1;
select case when k = 'q' then 1.5 when k = 'q' then 1 when k = 'q' then null else 2 end from t1;
select case when k = 'q' then 1 when 1 = 0 then 1 when k = 'q' then null else 2 end from t1;
select case when k = 'q' then 1.5 when 1 = 0 then 1 when k = 'q' then 3 else 2 end from t1;


evaluate 'Case 7: more forms of the crash';
select case 'q' when k then 12345678901234567890 when 'z' then 1 when k then null else 2 end from t1;
select i from t1 where case 'q' when k then 1.5 when 'z' then 1 when k then null else 2 end = 2;
select k from t1 order by case 'q' when k then 1.5 when 'z' then 1 when k then null else 2 end;
create table t_ins (n numeric (10, 2));
insert into t_ins select case 'q' when k then 1.5 when 'z' then 1 when k then null else 2 end from t1;
select * from t_ins;
select case 'q' when k then 1.5 else case 'q' when k then 1.5 when 'z' then 1 when k then null else 2 end end from t1;
select case 1 when char_length (k) + 5 then 1.5 when 2 then 1 when char_length (k) then null else 2 end from t1;
drop table t1, t_fold, t_nofold, t_ins;
