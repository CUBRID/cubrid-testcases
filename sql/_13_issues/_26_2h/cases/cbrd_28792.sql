/**
 *  This test case verifies CBRD-28792: a view holding a SEMI / ANTI JOIN whose ON condition folds to a constant
 *  cannot be read
 *
 *  CREATE VIEW stores the query printed after the semantic check, and each query of the view checks that text
 *  again. The semantic check passed ON t1.c1 = t2.c1 OR 1 = 1, which reads the outer table, but its constant folding
 *  turned the ON condition into a constant, so the view stored ON 1=1 and every query of the view failed because the
 *  ON condition no longer read the outer table. In a derived table the folded true value was also cut, and the join
 *  was stored without ON. The semantic check now keeps the ON condition of a SEMI or ANTI JOIN as written, so the
 *  view stores the ON condition that passed the check. The cases check the stored definition and the rows of each
 *  view.
 *
 *  Coverage:
 *    Case 1:  views whose SEMI JOIN ON folds to true and whose ANTI JOIN ON folds to false keep the ON condition
 *             as written and return all rows
 *    Case 2:  a SEMI JOIN and an ANTI JOIN in a derived table, with an ON that folds to true, keep the ON
 *             condition as written and return all rows
 */

drop view if exists v1, v2, v3, v4;
drop table if exists t1, t2, t3;

create table t1 (c1 int);
insert into t1 values (1), (2);
create table t2 (c1 int);
insert into t2 values (1);
-- t3 stays empty: an ANTI JOIN whose ON is true keeps the outer rows only when its inner table is empty
create table t3 (c1 int);


evaluate 'Case 1: views whose SEMI JOIN ON folds to true and whose ANTI JOIN ON folds to false keep the ON condition as written and return all rows';
create view v1 as select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 or 1 = 1;
create view v2 as select t1.c1 from t1 anti join t2 on t1.c1 = t2.c1 and 1 = 0;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v1', 'v2') order by 1;
select c1 from v1 order by 1;
select c1 from v2 order by 1;


evaluate 'Case 2: a SEMI JOIN and an ANTI JOIN in a derived table, with an ON that folds to true, keep the ON condition as written and return all rows';
create view v3 as select dt.c1 from (select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 or 1 = 1) dt;
create view v4 as select dt.c1 from (select t1.c1 from t1 anti join t3 on t1.c1 = t3.c1 or 1 = 1) dt;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v3', 'v4') order by 1;
select c1 from v3 order by 1;
select c1 from v4 order by 1;


drop view v1, v2, v3, v4;
drop table t1, t2, t3;
