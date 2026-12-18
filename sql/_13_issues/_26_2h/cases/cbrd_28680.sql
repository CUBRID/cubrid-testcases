/**
 *  This test case verifies CBRD-28680: a NATURAL JOIN gave its join columns no data type
 *
 *  NATURAL JOIN builds the condition l.c = r.c with column references that kept only the type
 *  class of each column, not its precision, scale or collation. A hash join keyed a NUMERIC column
 *  with the default NUMERIC(40,0) domain, so keys of different scales never matched, an output
 *  column read from the build-side key came back with the wrong precision (a debug server
 *  asserted), and a hash or merge join on case-insensitive strings compared them as binary.
 *  The fix gives each generated reference the type of its column, so a NATURAL JOIN returns what
 *  the explicit join of the same columns returns, on every join method.
 *
 *  Coverage:
 *    Case 1:  NUMERIC(10,2) and NUMERIC(12,4) keys, hash join, the same rows as the nested loop join
 *    Case 2:  the same keys, NATURAL LEFT OUTER JOIN under a hash join, no NULL for a matched row
 *    Case 3:  the same keys from derived tables, hash join, the same rows as the nested loop join
 *    Case 4:  the same keys from CTEs, hash join, the same rows as the nested loop join
 *    Case 5:  the explicit join written as Case 1 is rewritten returns the same rows after Case 1
 *    Case 6:  two utf8_en_ci keys, hash and merge join, the same rows as the nested loop join
 *    Case 7:  a utf8_en_ci key and a utf8_bin key, the same rows as the explicit ON join
 *    Case 8:  a utf8_en_ci key and a utf8_ko_cs key fail with the error of the explicit ON join
 *    Case 9:  NUMERIC(10,2) keys, hash join, the build-side key in the select list keeps its values
 *    Case 10: NUMERIC(10) keys, select star, hash join, the shape of the reported query
 */

drop table if exists nj_emp, nj_sal, nj_salw, nj_dept, nj_budget, nj_ci_l, nj_ci_r, nj_bin_r, nj_ko_r;

create table nj_emp (id numeric(10,2), name varchar(10));
create table nj_sal (id numeric(10,2), salary numeric(10,2));
create table nj_salw (id numeric(12,4), salary numeric(10,2));
-- no value of a scale-2 column ends in .00, which the CCI run prints with one zero
insert into nj_emp values (1.5, 'tony'), (2.25, 'kane'), (3.5, 'usagi'), (4.75, 'solo');
insert into nj_sal values (1.5, 11.5), (2.25, 12.25), (3.5, 6.75);
insert into nj_salw values (1.5, 10.5), (2.25, 13.25), (3.5, 5.75);

create table nj_dept (id numeric(10), dname varchar(10));
create table nj_budget (id numeric(10), budget numeric(10));
insert into nj_dept values (1, 'sales'), (2, 'dev'), (3, 'qa');
insert into nj_budget values (1, 100), (2, 200), (2, 250);

create table nj_ci_l (k varchar(10) collate utf8_en_ci, a int);
create table nj_ci_r (k varchar(10) collate utf8_en_ci, b int);
create table nj_bin_r (k varchar(10) collate utf8_bin, b int);
insert into nj_ci_l values ('A', 1), ('b', 2);
insert into nj_ci_r values ('a', 10), ('B', 20);
insert into nj_bin_r values ('a', 10), ('A', 30);
create table nj_ko_r (k varchar(10) collate utf8_ko_cs, b int);
insert into nj_ko_r values ('A', 10), ('b', 20);

-- the use_hash, use_merge and use_nl hints fix the join method; --@queryplan shows that it took effect
evaluate 'Case 1: NUMERIC(10,2) and NUMERIC(12,4) keys, hash join, the same rows as the nested loop join';
--@queryplan
select /*+ use_hash */ e.name, s.salary from nj_emp e natural join nj_salw s order by 1, 2;
select /*+ use_nl */ e.name, s.salary from nj_emp e natural join nj_salw s order by 1, 2;

evaluate 'Case 2: the same keys, NATURAL LEFT OUTER JOIN under a hash join, no NULL for a matched row';
--@queryplan
select /*+ use_hash */ e.name, s.salary from nj_emp e natural left outer join nj_salw s order by 1, 2;
select /*+ use_nl */ e.name, s.salary from nj_emp e natural left outer join nj_salw s order by 1, 2;

evaluate 'Case 3: the same keys from derived tables, hash join, the same rows as the nested loop join';
--@queryplan
select /*+ use_hash */ e.name, s.salary from (select id, name from nj_emp) e natural join (select id, salary from nj_salw) s order by 1, 2;
select /*+ use_nl */ e.name, s.salary from (select id, name from nj_emp) e natural join (select id, salary from nj_salw) s order by 1, 2;

evaluate 'Case 4: the same keys from CTEs, hash join, the same rows as the nested loop join';
--@queryplan
with e as (select id, name from nj_emp), s as (select id, salary from nj_salw) select /*+ use_hash */ e.name, s.salary from e natural join s order by 1, 2;
with e as (select id, name from nj_emp), s as (select id, salary from nj_salw) select /*+ use_nl */ e.name, s.salary from e natural join s order by 1, 2;

-- Case 1 is rewritten to this text, so this statement takes the plan that Case 1 cached
evaluate 'Case 5: the explicit join written as Case 1 is rewritten returns the same rows after Case 1';
select /*+ use_hash */ e.name, s.salary from nj_emp e, nj_salw s where e.id = s.id order by 1, 2;

evaluate 'Case 6: two utf8_en_ci keys, hash and merge join, the same rows as the nested loop join';
--@queryplan
select /*+ use_hash */ l.a, r.b from nj_ci_l l natural join nj_ci_r r order by 1, 2;
--@queryplan
select /*+ use_merge */ l.a, r.b from nj_ci_l l natural join nj_ci_r r order by 1, 2;
select /*+ use_nl */ l.a, r.b from nj_ci_l l natural join nj_ci_r r order by 1, 2;

evaluate 'Case 7: a utf8_en_ci key and a utf8_bin key, the same rows as the explicit ON join';
select /*+ use_nl */ l.a, r.b from nj_ci_l l natural join nj_bin_r r order by 1, 2;
--@queryplan
select /*+ use_hash */ l.a, r.b from nj_ci_l l natural join nj_bin_r r order by 1, 2;
select /*+ use_nl */ l.a, r.b from nj_ci_l l join nj_bin_r r on l.k = r.k order by 1, 2;

-- before the fix the natural joins of Case 8 ran and returned rows that depended on the join method
evaluate 'Case 8: a utf8_en_ci key and a utf8_ko_cs key fail with the error of the explicit ON join';
select /*+ use_nl */ l.a, r.b from nj_ci_l l natural join nj_ko_r r order by 1, 2;
select /*+ use_hash */ l.a, r.b from nj_ci_l l natural join nj_ko_r r order by 1, 2;
select /*+ use_nl */ l.a, r.b from nj_ci_l l join nj_ko_r r on l.k = r.k order by 1, 2;


-- a debug server without the fix aborts at Case 9, so it runs after the cases that print wrong rows
evaluate 'Case 9: NUMERIC(10,2) keys, hash join, the build-side key in the select list keeps its values';
--@queryplan
select /*+ use_hash */ e.name, s.id, s.salary from nj_emp e natural join nj_sal s order by 1, 2;
select /*+ use_nl */ e.name, s.id, s.salary from nj_emp e natural join nj_sal s order by 1, 2;

evaluate 'Case 10: NUMERIC(10) keys, select star, hash join, the shape of the reported query';
--@queryplan
select /*+ use_hash */ * from nj_dept natural join nj_budget order by 1, 3;
select /*+ use_nl */ * from nj_dept natural join nj_budget order by 1, 3;

drop table nj_emp, nj_sal, nj_salw, nj_dept, nj_budget, nj_ci_l, nj_ci_r, nj_bin_r, nj_ko_r;
