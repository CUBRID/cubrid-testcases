/**
 *  This test case verifies CBRD-28183: Group the aggregated tables below the joins when statistics show it pays
 *  (group-by placement)
 *
 *  A joining, aggregating block may group the table that holds the aggregate arguments in a derived table
 *  (gbp_N in the plan) before the join, when the statistics show that it surely pays. The results must not
 *  change, and the hint NO_PUSH_GROUP_BY keeps a block as it is. The cases check by their plans which blocks
 *  are rewritten and which are left as they are, and by their rows that the rewritten blocks return the
 *  rows of the original ones.
 *
 *  Coverage:
 *    Case 1:  an outer join and COUNT (TPC-H Q13 shape) groups t_ord in a derived table
 *    Case 2:  the same block run serially groups t_ord in a derived table
 *    Case 3:  an equality on the outer key keeps the index join
 *    Case 4:  the aggregates of customers with and without orders under the derived table
 *    Case 5:  an inner join (TPC-H Q10 shape) drops the outer GROUP BY
 *    Case 6:  an aggregate without GROUP BY, over rows and over no row
 *    Case 7:  a DISTINCT aggregate, an OR, two aggregates in one item and ROLLUP keep the block
 *    Case 8:  bound values
 *    Case 9:  the rewritten blocks and the same blocks with NO_PUSH_GROUP_BY give the same rows
 *    Case 10: RIGHT OUTER JOIN, and HAVING over the re-aggregated values
 *    Case 11: a derived table of two tables before a LEFT OUTER JOIN
 *    Case 12: an argument that may fail on the rows the join drops, and values that compare equal without
 *             being the same, keep the block
 *    Case 13: an equality of two columns of different types does not fix the GROUP BY key
 *    Case 14: an ORDERBY_NUM () condition on a column, and a LIMIT over the groups in key order, keep the block
 *    Case 15: a null-supplying table is not grouped alone when an aggregate argument is not NULL on its
 *             NULL-extended rows
 *    Case 16: an aggregate before another conjunct or operand does not hide it
 *    Case 17: a small table joined to C only through another table keeps the block
 */

drop table if exists t_ord, t_cust, t_nat;
create table t_nat (n_id int primary key, n_name varchar(20));
create table t_cust (c_id int primary key, c_name varchar(40), c_nat int, foreign key (c_nat) references t_nat (n_id));
create table t_ord (o_id int primary key, o_cust int, o_amount int, o_cmt varchar(40), foreign key (o_cust) references t_cust (c_id));

insert into t_nat select rownum, 'nat' || rownum from db_root connect by level <= 5;
-- 2000 customers, the 500 with c_id over 1500 have no order
insert into t_cust select rownum, 'cust' || rownum, mod(rownum, 5) + 1 from db_root connect by level <= 2000;
-- 60000 orders, 40 per customer 1 to 1500, some amounts NULL, some comments with special requests
insert into t_ord
  select rownum, mod(rownum, 1500) + 1,
         case when mod(rownum, 7) = 0 then null else mod(rownum, 100) end,
         case when mod(rownum, 11) = 0 then 'special requests' else 'normal' end
  from db_root connect by level <= 60000;
-- orders with a NULL customer join no customer
insert into t_ord select 60000 + rownum, null, 1, 'normal' from db_root connect by level <= 10;
update statistics on t_nat, t_cust, t_ord with fullscan;

evaluate 'Case 1: an outer join and COUNT (TPC-H Q13 shape) groups t_ord in a derived table; result = plan with gbp';
--@queryplan
select c_count, count(*) as custdist
from (select c_id, count(o_id) as c_count
      from t_cust left outer join t_ord on c_id = o_cust and o_cmt not like '%special%'
      group by c_id) x
group by c_count order by custdist desc, c_count desc;

evaluate 'Case 2: the same block run serially groups t_ord in a derived table; result = plan with gbp';
--@queryplan
select /*+ PARALLEL(0) */ c_id, count(o_id) as c_count
from t_cust left outer join t_ord on c_id = o_cust and o_cmt not like '%special%'
group by c_id order by 2 desc, 1 limit 5;

evaluate 'Case 3: an equality on the outer key keeps the index join; result = plan without gbp';
--@queryplan
select c_id, count(o_id) from t_cust left outer join t_ord on c_id = o_cust where c_id = 5 group by c_id;

evaluate 'Case 4: the aggregates of customers with and without orders under the derived table; result = 500 rows (0, 1, nulls) and 1500 rows (40, 40, values)';
--@queryplan
select c_o, c_star, s is null, mn is null, mx is null, a is null, count(*)
from (select c_id, count(o_id) as c_o, count(*) as c_star, sum(o_amount) as s, min(o_amount) as mn,
             max(o_amount) as mx, avg(o_amount) as a
      from t_cust left outer join t_ord on c_id = o_cust
      group by c_id) x
group by c_o, c_star, s is null, mn is null, mx is null, a is null order by 1, 2, 3;
select c_id, count(o_id), count(*), sum(o_amount), min(o_amount), max(o_amount), avg(o_amount)
from t_cust left outer join t_ord on c_id = o_cust
group by c_id order by c_id limit 3;

evaluate 'Case 5: an inner join (TPC-H Q10 shape) drops the outer GROUP BY; result = plan with gbp and no outer group by';
--@queryplan
select c_id, c_name, sum(o_amount) as rev, n_name
from t_cust, t_ord, t_nat
where c_id = o_cust and c_nat = n_id and o_cmt = 'normal'
group by c_id, c_name, n_name order by rev desc, c_id limit 10;

evaluate 'Case 6: an aggregate without GROUP BY, over rows and over no row; result = plan with gbp, then 0, 0, NULL, NULL';
--@queryplan
select count(o_id), count(*), sum(o_amount), cast(avg(o_amount) as numeric(12,4)) from t_cust, t_ord where c_id = o_cust and c_nat <> 3;
--@queryplan
select count(o_id), count(*), sum(o_amount), avg(o_amount) from t_cust, t_ord where c_id = o_cust and c_nat <> 3 and o_cmt = 'none';

evaluate 'Case 7: a DISTINCT aggregate, an OR, two aggregates in one item and ROLLUP keep the block; result = plans without gbp';
--@queryplan
select c_nat, count(distinct o_amount) from t_cust, t_ord where c_id = o_cust group by c_nat order by 1;
--@queryplan
select c_nat, sum(o_amount) from t_cust, t_ord where c_id = o_cust and (o_amount > 50 or c_nat = 1) group by c_nat order by 1;
--@queryplan
select c_nat, sum(o_amount) + count(*) from t_cust, t_ord where c_id = o_cust group by c_nat order by 1;
select c_nat, sum(o_amount) from t_cust, t_ord where c_id = o_cust group by c_nat with rollup order by 1;

evaluate 'Case 8: bound values';
prepare q1 from 'select c_id, count(*), sum(o_amount) from t_cust, t_ord where c_id = o_cust and o_cmt = ? group by c_id order by 3 desc, 1 limit 5';
execute q1 using 'normal';
execute q1 using 'special requests';
execute q1 using 'none';
deallocate prepare q1;

evaluate 'Case 9: the rewritten blocks and the same blocks with NO_PUSH_GROUP_BY give the same rows; result = 0 rows for each EXCEPT';
--@queryplan
select c_id, count(o_id), count(*), sum(o_amount), avg(o_amount)
from t_cust left outer join t_ord on c_id = o_cust group by c_id
except
select /*+ NO_PUSH_GROUP_BY */ c_id, count(o_id), count(*), sum(o_amount), avg(o_amount)
from t_cust left outer join t_ord on c_id = o_cust group by c_id;
--@queryplan
select /*+ NO_PUSH_GROUP_BY */ c_id, count(o_id), count(*), sum(o_amount), avg(o_amount)
from t_cust left outer join t_ord on c_id = o_cust group by c_id
except
select c_id, count(o_id), count(*), sum(o_amount), avg(o_amount)
from t_cust left outer join t_ord on c_id = o_cust group by c_id;
--@queryplan
select c_nat, max(o_amount), min(o_id), count(o_amount) from t_cust, t_ord where c_id = o_cust group by c_nat
except
select /*+ NO_PUSH_GROUP_BY */ c_nat, max(o_amount), min(o_id), count(o_amount) from t_cust, t_ord where c_id = o_cust group by c_nat;
-- the query of Case 1 with NO_PUSH_GROUP_BY
--@queryplan
select /*+ NO_PUSH_GROUP_BY */ c_count, count(*) as custdist
from (select /*+ NO_PUSH_GROUP_BY */ c_id, count(o_id) as c_count
      from t_cust left outer join t_ord on c_id = o_cust and o_cmt not like '%special%'
      group by c_id) x
group by c_count order by custdist desc, c_count desc;

evaluate 'Case 10: RIGHT OUTER JOIN, and HAVING over the re-aggregated values; result = plans with gbp';
--@queryplan
select c_nat, count(o_id), sum(o_amount) from t_ord right outer join t_cust on c_id = o_cust
group by c_nat having count(o_id) > 0 order by 1;
--@queryplan
select c_id, sum(o_amount) from t_cust, t_ord where c_id = o_cust group by c_id having sum(o_amount) > 1680 order by 1;

evaluate 'Case 11: a derived table of two tables before a LEFT OUTER JOIN keeps the ON at its place; result = plan with gbp, the same rows as with NO_PUSH_GROUP_BY';
drop table if exists t_li;
create table t_li (l_id int primary key, l_ord int, l_qty int);
insert into t_li select rownum, mod(rownum, 60000) + 1, mod(rownum, 7) from db_root connect by level <= 120000;
update statistics on t_li with fullscan;
--@queryplan
select c_id, n_name, sum(l_qty) from t_li, t_ord, t_cust left outer join t_nat on c_nat = n_id
where l_ord = o_id and o_cust = c_id group by c_id, n_name order by 3 desc, 1 limit 5;
select /*+ NO_PUSH_GROUP_BY */ c_id, n_name, sum(l_qty) from t_li, t_ord, t_cust left outer join t_nat on c_nat = n_id
where l_ord = o_id and o_cust = c_id group by c_id, n_name order by 3 desc, 1 limit 5;

evaluate 'Case 12: an argument that may fail on the rows the join drops, and values that compare equal without being the same, keep the block; result = plans without gbp';
drop table if exists t_val;
create table t_val (v_id int primary key, v_cust int, v_n numeric(5,2), v_m monetary, v_d double, v_vn numeric, v_f float, v_i int);
-- customers 1 and 6 are both in c_nat 2, the row with 999.99 meets no customer
insert into t_val select rownum, decode(rownum, 1, 5000, decode(sign(rownum - 51), -1, 6, 1)), decode(rownum, 1, 999.99, 1.00),
  decode(sign(rownum - 51), -1, $10, \10), decode(sign(rownum - 51), -1, -0.0, 0.0), decode(sign(rownum - 51), -1, 1.5, 1.50),
  16777216, decode(sign(rownum - 51), -1, 16777216, 16777217)
  from db_root connect by level <= 100;
update statistics on t_val with fullscan;
--@queryplan
select c_nat, max(cast(v_n as numeric(4,1))) from t_cust, t_val where c_id = v_cust group by c_nat;
--@queryplan
select c_nat, min(v_m), max(v_d), min(v_vn) from t_cust, t_val where c_id = v_cust group by c_nat order by 1;

evaluate 'Case 13: an equality of two columns of different types does not fix the GROUP BY key; result = 1 row';
drop table if exists t_key;
create table t_key (k_id int primary key);
insert into t_key values (16777216), (16777217);
update statistics on t_key with fullscan;
--@queryplan
select cast(v_f as bigint), sum(v_cust) from t_val, t_key where v_f = v_i and v_i = k_id group by v_f order by 2 desc;

evaluate 'Case 14: an ORDERBY_NUM () condition on a column, and a LIMIT over the groups in key order, keep the block; result = plans without gbp';
--@queryplan
select c_id, sum(o_amount) from t_cust, t_ord where c_id = o_cust group by c_id order by 2 desc, 1 for orderby_num() <= 5 and c_id > 0;
--@queryplan
select c_id, sum(o_amount) from t_cust, t_ord where c_id = o_cust group by c_id order by c_id limit 5;
--@queryplan
select c_id, sum(o_amount) from t_cust, t_ord where c_id = o_cust group by c_id limit 5;

evaluate 'Case 15: a null-supplying table is not grouped alone when an aggregate argument is not NULL on its NULL-extended rows; result = plan without gbp, (0, 1) for 500 customers';
--@queryplan
select c_o, s, count(*)
from (select c_id, count(o_id) as c_o, sum(1) as s from t_cust left outer join t_ord on c_id = o_cust group by c_id) x
group by c_o, s order by 1, 2;

evaluate 'Case 16: an aggregate before another conjunct or operand does not hide it; result = plans without gbp, 0 rows then 5 rows twice';
-- a nation has two distinct o_cmt, and o_id * 0 is the same value in every row
--@queryplan
select c_nat, sum(o_amount) from t_cust, t_ord where c_id = o_cust group by c_nat having sum(o_amount) > 0 and count(distinct o_cmt) > 3 order by 1;
--@queryplan
select c_nat, sum(o_amount) from t_cust, t_ord where c_id = o_cust group by c_nat having sum(o_amount) > 0 and o_id * 0 = 0 order by 1;
--@queryplan
select c_nat, sum(o_amount) + abs(o_id) * 0 from t_cust, t_ord where c_id = o_cust group by c_nat order by 1;

evaluate 'Case 17: a small table joined to C only through another table keeps the block; result = plan without gbp';
-- t_pick holds 2 of the 5 values of c_nat, and joins t_ord only through t_cust
drop table if exists t_pick;
create table t_pick (p_id int primary key);
insert into t_pick values (1), (2);
update statistics on t_pick with fullscan;
--@queryplan
select p_id, sum(o_amount) from t_pick, t_cust, t_ord where p_id = c_nat and c_id = o_cust group by p_id order by 1;

drop table t_li, t_val, t_key, t_pick;
drop table t_ord, t_cust, t_nat;
