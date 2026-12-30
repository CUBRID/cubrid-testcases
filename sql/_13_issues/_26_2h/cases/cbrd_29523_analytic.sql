/**
 *  This test case verifies CBRD-29523: an analytic function over a prefix length index numbers the rows in a wrong order
 *
 *  The key of a prefix length index holds only the first characters of a value, so the rows of one key are not in
 *  the order of the column. An analytic function still skipped its sort when it read such an index. The fix sorts
 *  the rows on such an index. The queries name the index, except Case 7, and every key holds more than one value.
 *
 *  Coverage:
 *    Case 1:  ROW_NUMBER, RANK and DENSE_RANK
 *    Case 2:  a running SUM and LAG
 *    Case 3:  PARTITION BY the column, and PARTITION BY it with ORDER BY another column
 *    Case 4:  a descending prefix length index and the hint USE_DESC_IDX
 *    Case 5:  the first rows of a numbered derived table
 *    Case 6:  a join whose outer table is read through the index
 *    Case 7:  a query without an index name, with rows of NULL
 *    Case 8:  a prepared statement
 *    Case 9:  an index on the whole column still skips the sort
 */

drop table if exists t_pfx, t_desc, t_full, t_dim;

create table t_pfx (id int, s varchar(20), n int);
insert into t_pfx values (1, 'abcz', 1), (2, 'abca', 2), (3, 'abd', 4), (4, 'abdb', 8), (5, 'abcz', 16), (6, 'abda', 32), (7, 'abca', 64);
create index i_pfx_s on t_pfx (s(3));

create table t_desc (id int, s varchar(20), n int);
insert into t_desc select * from t_pfx;
create index i_desc_s on t_desc (s(3) desc);

create table t_full (id int, s varchar(20), n int);
insert into t_full select * from t_pfx;
create index i_full_s on t_full (s);

create table t_dim (id int primary key, name varchar(10));
insert into t_dim select id, 'n' || id from t_pfx;

evaluate 'Case 1: ROW_NUMBER, RANK and DENSE_RANK; result = the numbers follow the column';
select s, row_number() over (order by s) rn from t_pfx use index (i_pfx_s) where s > 'a' order by rn;
select id, s, rank() over (order by s) r, dense_rank() over (order by s) dr from t_pfx use index (i_pfx_s) where s > 'a' order by s, id;

evaluate 'Case 2: a running SUM and LAG; result = values of the rows before in the order of the column';
select id, s, sum(n) over (order by s) total from t_pfx use index (i_pfx_s) where s > 'a' order by s, id;
select s, lag(s) over (order by s) prev from t_pfx use index (i_pfx_s) where s > 'a' order by s, prev;

evaluate 'Case 3: PARTITION BY the column; result = 2 rows for abca and abcz, 1 row for the others';
select id, s, count(*) over (partition by s) cnt from t_pfx use index (i_pfx_s) where s > 'a' order by s, id;
select id, s, row_number() over (partition by s order by id desc) rn from t_pfx use index (i_pfx_s) where s > 'a' order by s, id;

evaluate 'Case 4: a descending prefix length index and USE_DESC_IDX; result = abdb first';
select s, row_number() over (order by s desc) rn from t_desc use index (i_desc_s) where s > 'a' order by rn;
select /*+ use_desc_idx */ s, row_number() over (order by s desc) rn from t_pfx use index (i_pfx_s) where s > 'a' order by rn;

evaluate 'Case 5: the first rows of a numbered derived table; result = abca, abca, abcz';
select s, rn from (select s, row_number() over (order by s) rn from t_pfx use index (i_pfx_s) where s > 'a') x where rn <= 3 order by rn;

evaluate 'Case 6: a join whose outer table is read through the index; result = the numbers follow the column';
select /*+ ordered use_nl */ t.s, row_number() over (order by t.s) rn from t_pfx t use index (i_pfx_s), t_dim d where t.s > 'a' and d.id = t.id order by rn;

evaluate 'Case 7: no index name, with rows of NULL; result = the numbers follow the column';
insert into t_pfx values (8, null, 128), (9, null, 256);
select s, row_number() over (order by s) rn from t_pfx where s > 'a' order by rn;
select s, row_number() over (order by s) rn from t_pfx order by rn;

evaluate 'Case 8: a prepared statement; result = abca first, then abd first';
prepare q from 'select s, row_number() over (order by s) rn from t_pfx use index (i_pfx_s) where s > ? order by rn';
execute q using 'a';
execute q using 'abcz';
deallocate prepare q;

evaluate 'Case 9: an index on the whole column still skips the sort, a prefix length index does not';
set trace on;
select s, row_number() over (order by s) rn from t_full use index (i_full_s) where s > 'a';
show trace;
select s, row_number() over (order by s) rn from t_pfx use index (i_pfx_s) where s > 'a';
show trace;
set trace off;

drop table t_pfx, t_desc, t_full, t_dim;
