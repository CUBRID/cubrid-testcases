/**
 *  This test case verifies CBRD-29592: csql and CAS crash when a query joining 28 or more tables uses an analytic
 *  function
 *
 *  The optimizer makes no plan for a query that joins more than 27 tables or lists more than 64 tables in FROM, and
 *  such a query runs with a simple plan that joins the tables in the order of FROM. The code that looks for a sort of
 *  an analytic function to skip read the missing plan, so the client ended with a segmentation fault. So did the code
 *  that looks for an index to read MIN or MAX from. The fix does neither when the optimizer made no plan.
 *
 *  A path expression joins one more table for each reference that it follows, so a query with one table in FROM can
 *  join more than 27 tables too.
 *
 *  t_num joins to itself on its primary key, and t_one holds one row, so that every query has the rows of a1 whatever
 *  the number of tables is. Cases 1 and 4 are controls that the optimizer plans, and they ran before the fix too. So
 *  did Case 7, because the join and the GROUP BY move into a derived table and the query that ranks reads one table.
 *  A chain of 27 joined tables is left out - the planner allocates 1 GB for it (see cbrd_27138.sql).
 *
 *  Coverage:
 *    Case 1:  2 joined tables print the rank, the sum and the count of each row
 *    Case 2:  28 joined tables print the rows of Case 1
 *    Case 3:  28 tables joined with INNER JOIN print the rows of Case 1
 *    Case 4:  64 listed tables, the most that the optimizer plans, print the rows of Case 1
 *    Case 5:  65 listed tables print the rows of Case 1
 *    Case 6:  28 joined tables number the rows in the order of an index when the function sorts by the index columns
 *    Case 7:  28 joined tables with GROUP BY and HAVING rank the groups
 *    Case 8:  28 joined tables in a derived table, a CTE and INSERT SELECT give the ranks of Case 1
 *    Case 9:  a prepared query of 28 joined tables prints the ranks of the rows that each bind value selects
 *    Case 10: 28 joined tables with OVER () and ROWNUM number the rows that ROWNUM keeps
 *    Case 11: 28 joined tables rank the rows by a correlated subquery that reads the last table
 *    Case 12: a path expression of 28 references gives the MIN, the MAX and the ranks that a short one gives
 */

drop table if exists t_num, t_one, t_idx, t_ins, t_path;
create table t_num (id int primary key, val int, grp varchar (10));
insert into t_num values (1, 10, 'a'), (2, 10, 'b'), (3, 20, 'a'), (4, null, 'b');
insert into t_num values (5, 20, 'a'), (6, 30, null), (7, 5, 'c');
create table t_one (id int);
insert into t_one values (1);
create table t_idx (id int, val int);
insert into t_idx select id, val from t_num;
create index i_idx_val_id on t_idx (val, id);
create table t_ins (id int, rnk int);
create table t_path (id int not null, val int, nxt t_path) dont_reuse_oid;
create index i_path_id on t_path (id);
create index i_path_val on t_path (val);
insert into t_path values (1, null, null), (2, 20, null), (3, 10, null), (4, 30, null);
update t_path set nxt = (select t_path from t_path where id = 2) where id < 4;

evaluate 'Case 1: 2 joined tables print the rank, the sum and the count of each row';
select a1.id, rank () over (order by a1.val) as rnk, sum (a1.id) over (partition by a1.grp order by a1.id) as part_sum,
  count (*) over () as cnt
from
  t_num a1, t_num a2
where
  a1.id = a2.id
order by 1;

evaluate 'Case 2: 28 joined tables print the rows of Case 1';
select a1.id, rank () over (order by a1.val) as rnk, sum (a1.id) over (partition by a1.grp order by a1.id) as part_sum,
  count (*) over () as cnt
from
  t_num a1, t_num a2, t_num a3, t_num a4, t_num a5, t_num a6, t_num a7, t_num a8, t_num a9, t_num a10,
  t_num a11, t_num a12, t_num a13, t_num a14, t_num a15, t_num a16, t_num a17, t_num a18, t_num a19, t_num a20,
  t_num a21, t_num a22, t_num a23, t_num a24, t_num a25, t_num a26, t_num a27, t_num a28
where
  a1.id = a2.id and a2.id = a3.id and a3.id = a4.id and a4.id = a5.id and a5.id = a6.id and a6.id = a7.id
  and a7.id = a8.id and a8.id = a9.id and a9.id = a10.id and a10.id = a11.id and a11.id = a12.id
  and a12.id = a13.id and a13.id = a14.id and a14.id = a15.id and a15.id = a16.id and a16.id = a17.id
  and a17.id = a18.id and a18.id = a19.id and a19.id = a20.id and a20.id = a21.id and a21.id = a22.id
  and a22.id = a23.id and a23.id = a24.id and a24.id = a25.id and a25.id = a26.id and a26.id = a27.id
  and a27.id = a28.id
order by 1;

evaluate 'Case 3: 28 tables joined with INNER JOIN print the rows of Case 1';
select a1.id, rank () over (order by a1.val) as rnk, sum (a1.id) over (partition by a1.grp order by a1.id) as part_sum,
  count (*) over () as cnt
from
  t_num a1
  inner join t_num a2 on a1.id = a2.id
  inner join t_num a3 on a2.id = a3.id
  inner join t_num a4 on a3.id = a4.id
  inner join t_num a5 on a4.id = a5.id
  inner join t_num a6 on a5.id = a6.id
  inner join t_num a7 on a6.id = a7.id
  inner join t_num a8 on a7.id = a8.id
  inner join t_num a9 on a8.id = a9.id
  inner join t_num a10 on a9.id = a10.id
  inner join t_num a11 on a10.id = a11.id
  inner join t_num a12 on a11.id = a12.id
  inner join t_num a13 on a12.id = a13.id
  inner join t_num a14 on a13.id = a14.id
  inner join t_num a15 on a14.id = a15.id
  inner join t_num a16 on a15.id = a16.id
  inner join t_num a17 on a16.id = a17.id
  inner join t_num a18 on a17.id = a18.id
  inner join t_num a19 on a18.id = a19.id
  inner join t_num a20 on a19.id = a20.id
  inner join t_num a21 on a20.id = a21.id
  inner join t_num a22 on a21.id = a22.id
  inner join t_num a23 on a22.id = a23.id
  inner join t_num a24 on a23.id = a24.id
  inner join t_num a25 on a24.id = a25.id
  inner join t_num a26 on a25.id = a26.id
  inner join t_num a27 on a26.id = a27.id
  inner join t_num a28 on a27.id = a28.id
order by 1;

evaluate 'Case 4: 64 listed tables print the rows of Case 1';
select a1.id, rank () over (order by a1.val) as rnk, sum (a1.id) over (partition by a1.grp order by a1.id) as part_sum,
  count (*) over () as cnt
from
  t_num a1, t_one a2, t_one a3, t_one a4, t_one a5, t_one a6, t_one a7, t_one a8, t_one a9, t_one a10,
  t_one a11, t_one a12, t_one a13, t_one a14, t_one a15, t_one a16, t_one a17, t_one a18, t_one a19, t_one a20,
  t_one a21, t_one a22, t_one a23, t_one a24, t_one a25, t_one a26, t_one a27, t_one a28, t_one a29, t_one a30,
  t_one a31, t_one a32, t_one a33, t_one a34, t_one a35, t_one a36, t_one a37, t_one a38, t_one a39, t_one a40,
  t_one a41, t_one a42, t_one a43, t_one a44, t_one a45, t_one a46, t_one a47, t_one a48, t_one a49, t_one a50,
  t_one a51, t_one a52, t_one a53, t_one a54, t_one a55, t_one a56, t_one a57, t_one a58, t_one a59, t_one a60,
  t_one a61, t_one a62, t_one a63, t_one a64
order by 1;

evaluate 'Case 5: 65 listed tables print the rows of Case 1';
select a1.id, rank () over (order by a1.val) as rnk, sum (a1.id) over (partition by a1.grp order by a1.id) as part_sum,
  count (*) over () as cnt
from
  t_num a1, t_one a2, t_one a3, t_one a4, t_one a5, t_one a6, t_one a7, t_one a8, t_one a9, t_one a10,
  t_one a11, t_one a12, t_one a13, t_one a14, t_one a15, t_one a16, t_one a17, t_one a18, t_one a19, t_one a20,
  t_one a21, t_one a22, t_one a23, t_one a24, t_one a25, t_one a26, t_one a27, t_one a28, t_one a29, t_one a30,
  t_one a31, t_one a32, t_one a33, t_one a34, t_one a35, t_one a36, t_one a37, t_one a38, t_one a39, t_one a40,
  t_one a41, t_one a42, t_one a43, t_one a44, t_one a45, t_one a46, t_one a47, t_one a48, t_one a49, t_one a50,
  t_one a51, t_one a52, t_one a53, t_one a54, t_one a55, t_one a56, t_one a57, t_one a58, t_one a59, t_one a60,
  t_one a61, t_one a62, t_one a63, t_one a64, t_one a65
order by 1;

evaluate 'Case 6: 28 joined tables number the rows in the order of an index';
select id, val, num
from (
select a1.id, a1.val, row_number () over (order by a1.val, a1.id) as num
from
  t_idx a1, t_idx a2, t_idx a3, t_idx a4, t_idx a5, t_idx a6, t_idx a7, t_idx a8, t_idx a9, t_idx a10,
  t_idx a11, t_idx a12, t_idx a13, t_idx a14, t_idx a15, t_idx a16, t_idx a17, t_idx a18, t_idx a19, t_idx a20,
  t_idx a21, t_idx a22, t_idx a23, t_idx a24, t_idx a25, t_idx a26, t_idx a27, t_idx a28
where
  a1.id = a2.id and a2.id = a3.id and a3.id = a4.id and a4.id = a5.id and a5.id = a6.id and a6.id = a7.id
  and a7.id = a8.id and a8.id = a9.id and a9.id = a10.id and a10.id = a11.id and a11.id = a12.id
  and a12.id = a13.id and a13.id = a14.id and a14.id = a15.id and a15.id = a16.id and a16.id = a17.id
  and a17.id = a18.id and a18.id = a19.id and a19.id = a20.id and a20.id = a21.id and a21.id = a22.id
  and a22.id = a23.id and a23.id = a24.id and a24.id = a25.id and a25.id = a26.id and a26.id = a27.id
  and a27.id = a28.id and a1.val > 0
) v
where num <= 4
order by num;

evaluate 'Case 7: 28 joined tables with GROUP BY and HAVING rank the groups';
select a1.grp, sum (a1.id) as id_sum, rank () over (order by sum (a1.id) desc) as rnk
from
  t_num a1, t_num a2, t_num a3, t_num a4, t_num a5, t_num a6, t_num a7, t_num a8, t_num a9, t_num a10,
  t_num a11, t_num a12, t_num a13, t_num a14, t_num a15, t_num a16, t_num a17, t_num a18, t_num a19, t_num a20,
  t_num a21, t_num a22, t_num a23, t_num a24, t_num a25, t_num a26, t_num a27, t_num a28
where
  a1.id = a2.id and a2.id = a3.id and a3.id = a4.id and a4.id = a5.id and a5.id = a6.id and a6.id = a7.id
  and a7.id = a8.id and a8.id = a9.id and a9.id = a10.id and a10.id = a11.id and a11.id = a12.id
  and a12.id = a13.id and a13.id = a14.id and a14.id = a15.id and a15.id = a16.id and a16.id = a17.id
  and a17.id = a18.id and a18.id = a19.id and a19.id = a20.id and a20.id = a21.id and a21.id = a22.id
  and a22.id = a23.id and a23.id = a24.id and a24.id = a25.id and a25.id = a26.id and a26.id = a27.id
  and a27.id = a28.id
group by a1.grp
having count (*) > 1
order by 1;

evaluate 'Case 8: 28 joined tables in a derived table, a CTE and INSERT SELECT give the ranks of Case 1';
select id, rnk
from (
select a1.id, rank () over (order by a1.val) as rnk
from
  t_num a1, t_num a2, t_num a3, t_num a4, t_num a5, t_num a6, t_num a7, t_num a8, t_num a9, t_num a10,
  t_num a11, t_num a12, t_num a13, t_num a14, t_num a15, t_num a16, t_num a17, t_num a18, t_num a19, t_num a20,
  t_num a21, t_num a22, t_num a23, t_num a24, t_num a25, t_num a26, t_num a27, t_num a28
where
  a1.id = a2.id and a2.id = a3.id and a3.id = a4.id and a4.id = a5.id and a5.id = a6.id and a6.id = a7.id
  and a7.id = a8.id and a8.id = a9.id and a9.id = a10.id and a10.id = a11.id and a11.id = a12.id
  and a12.id = a13.id and a13.id = a14.id and a14.id = a15.id and a15.id = a16.id and a16.id = a17.id
  and a17.id = a18.id and a18.id = a19.id and a19.id = a20.id and a20.id = a21.id and a21.id = a22.id
  and a22.id = a23.id and a23.id = a24.id and a24.id = a25.id and a25.id = a26.id and a26.id = a27.id
  and a27.id = a28.id
) v
order by id;
with c_rank as (
select a1.id, rank () over (order by a1.val) as rnk
from
  t_num a1, t_num a2, t_num a3, t_num a4, t_num a5, t_num a6, t_num a7, t_num a8, t_num a9, t_num a10,
  t_num a11, t_num a12, t_num a13, t_num a14, t_num a15, t_num a16, t_num a17, t_num a18, t_num a19, t_num a20,
  t_num a21, t_num a22, t_num a23, t_num a24, t_num a25, t_num a26, t_num a27, t_num a28
where
  a1.id = a2.id and a2.id = a3.id and a3.id = a4.id and a4.id = a5.id and a5.id = a6.id and a6.id = a7.id
  and a7.id = a8.id and a8.id = a9.id and a9.id = a10.id and a10.id = a11.id and a11.id = a12.id
  and a12.id = a13.id and a13.id = a14.id and a14.id = a15.id and a15.id = a16.id and a16.id = a17.id
  and a17.id = a18.id and a18.id = a19.id and a19.id = a20.id and a20.id = a21.id and a21.id = a22.id
  and a22.id = a23.id and a23.id = a24.id and a24.id = a25.id and a25.id = a26.id and a26.id = a27.id
  and a27.id = a28.id
)
select id, rnk from c_rank order by id;
insert into t_ins
select a1.id, rank () over (order by a1.val) as rnk
from
  t_num a1, t_num a2, t_num a3, t_num a4, t_num a5, t_num a6, t_num a7, t_num a8, t_num a9, t_num a10,
  t_num a11, t_num a12, t_num a13, t_num a14, t_num a15, t_num a16, t_num a17, t_num a18, t_num a19, t_num a20,
  t_num a21, t_num a22, t_num a23, t_num a24, t_num a25, t_num a26, t_num a27, t_num a28
where
  a1.id = a2.id and a2.id = a3.id and a3.id = a4.id and a4.id = a5.id and a5.id = a6.id and a6.id = a7.id
  and a7.id = a8.id and a8.id = a9.id and a9.id = a10.id and a10.id = a11.id and a11.id = a12.id
  and a12.id = a13.id and a13.id = a14.id and a14.id = a15.id and a15.id = a16.id and a16.id = a17.id
  and a17.id = a18.id and a18.id = a19.id and a19.id = a20.id and a20.id = a21.id and a21.id = a22.id
  and a22.id = a23.id and a23.id = a24.id and a24.id = a25.id and a25.id = a26.id and a26.id = a27.id
  and a27.id = a28.id;
select id, rnk from t_ins order by id;

evaluate 'Case 9: a prepared query of 28 joined tables prints the ranks of the rows that each bind value selects';
prepare p_rank from 'select a1.id, rank () over (order by a1.val) as rnk
from
  t_num a1, t_num a2, t_num a3, t_num a4, t_num a5, t_num a6, t_num a7, t_num a8, t_num a9, t_num a10,
  t_num a11, t_num a12, t_num a13, t_num a14, t_num a15, t_num a16, t_num a17, t_num a18, t_num a19, t_num a20,
  t_num a21, t_num a22, t_num a23, t_num a24, t_num a25, t_num a26, t_num a27, t_num a28
where
  a1.id = a2.id and a2.id = a3.id and a3.id = a4.id and a4.id = a5.id and a5.id = a6.id and a6.id = a7.id
  and a7.id = a8.id and a8.id = a9.id and a9.id = a10.id and a10.id = a11.id and a11.id = a12.id
  and a12.id = a13.id and a13.id = a14.id and a14.id = a15.id and a15.id = a16.id and a16.id = a17.id
  and a17.id = a18.id and a18.id = a19.id and a19.id = a20.id and a20.id = a21.id and a21.id = a22.id
  and a22.id = a23.id and a23.id = a24.id and a24.id = a25.id and a25.id = a26.id and a26.id = a27.id
  and a27.id = a28.id and a1.id > ?
order by 1
';
execute p_rank using 2;
execute p_rank using 5;
deallocate prepare p_rank;

evaluate 'Case 10: 28 joined tables with OVER () and ROWNUM number the rows that ROWNUM keeps';
select row_number () over () as num, count (*) over () as cnt
from
  t_num a1, t_num a2, t_num a3, t_num a4, t_num a5, t_num a6, t_num a7, t_num a8, t_num a9, t_num a10,
  t_num a11, t_num a12, t_num a13, t_num a14, t_num a15, t_num a16, t_num a17, t_num a18, t_num a19, t_num a20,
  t_num a21, t_num a22, t_num a23, t_num a24, t_num a25, t_num a26, t_num a27, t_num a28
where
  a1.id = a2.id and a2.id = a3.id and a3.id = a4.id and a4.id = a5.id and a5.id = a6.id and a6.id = a7.id
  and a7.id = a8.id and a8.id = a9.id and a9.id = a10.id and a10.id = a11.id and a11.id = a12.id
  and a12.id = a13.id and a13.id = a14.id and a14.id = a15.id and a15.id = a16.id and a16.id = a17.id
  and a17.id = a18.id and a18.id = a19.id and a19.id = a20.id and a20.id = a21.id and a21.id = a22.id
  and a22.id = a23.id and a23.id = a24.id and a24.id = a25.id and a25.id = a26.id and a26.id = a27.id
  and a27.id = a28.id and rownum <= 3
order by 1;

evaluate 'Case 11: 28 joined tables rank the rows by a correlated subquery that reads the last table';
select a1.id, rank () over (order by (select b.val from t_idx b where b.id = a28.id)) as rnk
from
  t_num a1, t_num a2, t_num a3, t_num a4, t_num a5, t_num a6, t_num a7, t_num a8, t_num a9, t_num a10,
  t_num a11, t_num a12, t_num a13, t_num a14, t_num a15, t_num a16, t_num a17, t_num a18, t_num a19, t_num a20,
  t_num a21, t_num a22, t_num a23, t_num a24, t_num a25, t_num a26, t_num a27, t_num a28
where
  a1.id = a2.id and a2.id = a3.id and a3.id = a4.id and a4.id = a5.id and a5.id = a6.id and a6.id = a7.id
  and a7.id = a8.id and a8.id = a9.id and a9.id = a10.id and a10.id = a11.id and a11.id = a12.id
  and a12.id = a13.id and a13.id = a14.id and a14.id = a15.id and a15.id = a16.id and a16.id = a17.id
  and a17.id = a18.id and a18.id = a19.id and a19.id = a20.id and a20.id = a21.id and a21.id = a22.id
  and a22.id = a23.id and a23.id = a24.id and a24.id = a25.id and a25.id = a26.id and a26.id = a27.id
  and a27.id = a28.id
order by 1;

evaluate 'Case 12: a path expression of 28 references gives the MIN, the MAX and the ranks that a short one gives';
select min (id) as id_min
from t_path
where nxt.nxt.id = 2;
select max (id) as id_max
from t_path
where nxt.nxt.id = 2;
select min (val) as val_min
from t_path
where nxt.nxt.id = 2;
select max (val) as val_max
from t_path
where nxt.nxt.id = 2;
select id, rank () over (order by val) as rnk
from t_path
where nxt.nxt.id = 2
order by 1;
select min (id) as id_min
from t_path
where nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.
    nxt.nxt.id = 2;
select max (id) as id_max
from t_path
where nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.
    nxt.nxt.id = 2;
select min (val) as val_min
from t_path
where nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.
    nxt.nxt.id = 2;
select max (val) as val_max
from t_path
where nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.
    nxt.nxt.id = 2;
select id, rank () over (order by val) as rnk
from t_path
where nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.nxt.
    nxt.nxt.id = 2
order by 1;

drop table t_num, t_one, t_idx, t_ins, t_path;
