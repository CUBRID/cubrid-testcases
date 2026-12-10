/**
 * This test case verifies CBRD-28051: the DDL-time fixed-part check also covers a column of the table itself and
 * DROP of a superclass
 * Scenario: 1) a self-referencing OBJECT column takes 8 bytes (an OID) in the fixed-length part, so CREATE and
 *              ALTER ... ADD of such a column over the maximum record size (16236 bytes, 16K page) fail.
 *           2) dropping a superclass whose attribute a subclass chose with INHERIT ... OF makes the subclass inherit
 *              the same-named attribute of another superclass; the DROP fails if that one makes the subclass too large.
 * Description: the DDL fails with ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE (-1434) and the schema does not change.
 *
 * Coverage:
 *   Case 1:  CREATE of a table with a self-referencing column over the limit is rejected and the table is not created
 *   Case 2:  a table with a self-referencing column at the limit is created and stores a row that refers to itself
 *   Case 3:  ALTER ... ADD of a self-referencing column over the limit is rejected and the table keeps its columns
 *   Case 4:  DROP of a superclass that would make its subclass inherit a larger same-named attribute over the limit
 *            is rejected, and the superclass stays and the subclass still takes rows
 */

drop table if exists t_self, t_self_ok, t_self2, c_sub, a_sup, b_sup;

evaluate 'Case 1: CREATE of a table with a self-referencing column over the limit is rejected; result = -1434 and no table';
-- 32 + 4 (bound bits) + 8 (self reference) + 16200 (bit(129600)) = 16244 bytes
create table t_self (r t_self, a bit(129600)) dont_reuse_oid;
select count (*) from db_class where class_name = 't_self';

evaluate 'Case 2: a table with a self-referencing column at the limit is created and stores a row that refers to itself; result = 1 row';
-- 32 + 4 + 8 + 16192 (bit(129536)) = 16236 bytes
create table t_self_ok (r t_self_ok, a bit(129536)) dont_reuse_oid;
insert into t_self_ok (a) values (B'1');
update t_self_ok set r = (select t_self_ok from t_self_ok);
select count (*) from t_self_ok where r is not null;

evaluate 'Case 3: ALTER ADD of a self-referencing column over the limit is rejected and the table keeps its columns; result = -1434';
create table t_self2 (a bit(129600)) dont_reuse_oid;
alter table t_self2 add column r t_self2;
select attr_name from db_attribute where class_name = 't_self2' order by def_order;

evaluate 'Case 4: DROP of a superclass that would make its subclass inherit an attribute over the limit is rejected; result = -1434 and 2 rows';
-- c_sub takes x from a_sup (1 byte); x of b_sup (16125 bytes) would make it 16241 bytes
create table a_sup (x bit(8));
create table b_sup (x bit(129000));
create table c_sub under a_sup, b_sup (c1 bigint, c2 bigint, c3 bigint, c4 bigint, c5 bigint, c6 bigint, c7 bigint,
  c8 bigint, c9 bigint, c10 bigint) inherit x of a_sup;
insert into c_sub (c1) values (1);
drop table a_sup;
select count (*) from db_class where class_name = 'a_sup';
insert into c_sub (c1) values (2);
select count (*) from c_sub;

drop table if exists c_sub, a_sup, b_sup, t_self_ok, t_self2, t_self;
