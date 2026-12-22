/**
 * This test case verifies CBRD-28051: inheritance DDL on a table with large STORAGE FORCE_INLINE values
 * Scenario: ADD SUPERCLASS, INHERIT (alone or attached to ADD COLUMN or ADD CLASS ATTRIBUTE), DROP SUPERCLASS,
 *           DROP or RENAME of a superclass column, and DROP of a superclass can give a class a wider fixed-length
 *           column without rewriting its rows, as ADD COLUMN does.
 *           A FORCE_INLINE value cannot move to out-of-row storage (OOS), so a row near the limit would no longer
 *           fit in a page.
 * Description: When such a DDL makes the smallest record of a class grow, the rows of that class are checked as for
 *              ADD COLUMN. If a row would not fit, the DDL fails with ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE (-1397), every
 *              class keeps its schema and the row stays updatable. Otherwise every later UPDATE of that row, and
 *              loading its unloaded data, would fail.
 *
 * Coverage:
 *   Case 1:  contrast - ADD COLUMN of a bit(1600) column that a row with a large FORCE_INLINE value cannot hold is
 *            rejected
 *   Case 2:  ADD SUPERCLASS of a class with a bit(1600) column is rejected, and the class keeps its schema and the
 *            row stays updatable
 *   Case 3:  INHERIT that switches a column from bit(8) to bit(1600) of another superclass is rejected
 *   Case 4:  DROP SUPERCLASS that makes a column resolve to bit(1600) of the other superclass is rejected
 *   Case 5:  DROP TABLE of a superclass that makes a column of its subclass resolve to bit(1600) is rejected, and
 *            the superclass is kept
 *   Case 6:  DROP COLUMN of a superclass column that a subclass inherits instead of a bit(1600) column is rejected
 *   Case 7:  RENAME COLUMN of a superclass column that a subclass inherits instead of a bit(1600) column is rejected
 *   Case 8:  without the large row, the ADD SUPERCLASS that Case 2 rejected is accepted, as the smallest record
 *            grows but every row fits
 *   Case 9:  without the large row, the DROP TABLE that Case 5 rejected is accepted, and the column resolves to
 *            bit(1600)
 *   Case 10: DROP TABLE of the superclass together with the subclass whose row cannot hold the wider column is
 *            accepted, as the subclass is dropped too
 *   Case 11: ADD COLUMN of an int column with an INHERIT that switches a column from bit(8) to bit(1600) is
 *            rejected, the int column is not added, the column keeps bit(8) and the row stays updatable
 *   Case 12: without the large row, the ADD COLUMN with INHERIT that Case 11 rejected is accepted, the int column
 *            is added and the column resolves to bit(1600)
 *   Case 13: ADD CLASS ATTRIBUTE of an int class attribute with an INHERIT that switches a column from bit(8) to
 *            bit(1600) is rejected, the class attribute is not added, the column keeps bit(8) and the row stays
 *            updatable
 *   Case 14: without the large row, the ADD CLASS ATTRIBUTE with INHERIT that Case 13 rejected is accepted, the
 *            class attribute is added and the column resolves to bit(1600)
 */

drop table if exists fi_add, fi_s_sub, fi_s_sup, fi_i_c, fi_i_a, fi_i_b, fi_d_c, fi_d_a, fi_d_b, fi_r_c, fi_r_a, fi_r_b;
drop table if exists fi_c_c, fi_c_a, fi_c_b, fi_n_c, fi_n_a, fi_n_b, fi_m_c, fi_m_a, fi_m_b, fi_w_c, fi_w_a, fi_w_b;
drop table if exists fi_k_c, fi_k_a, fi_k_b;

-- Each table with a content column gets a row with a 16100-byte FORCE_INLINE value that stays in the row.
-- fi_s_sub, fi_r_c, fi_w_c and fi_k_c also get a row with a 100-byte value, which Cases 8, 9, 12 and 14 keep.
-- A bit(1600) column takes 200 bytes and would make the row with the 16100-byte value 16356 bytes or more,
-- over the limit of 16236 bytes.
evaluate 'Case 1: contrast - ADD COLUMN of bit(1600) is rejected and the row stays updatable; result = -1397';
create table fi_add (id int, v int, content bit varying storage force_inline);
insert into fi_add values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table fi_add add column pad bit(1600);
select attr_name, data_type, prec from db_attribute where class_name = 'fi_add' order by def_order;
update fi_add set v = v + 1 where id = 1;
select id, v, bit_length (content) / 8 as bytes from fi_add order by id;

evaluate 'Case 2: ADD SUPERCLASS of a class with a bit(1600) column is rejected, the class keeps its schema and the row stays updatable; result = -1397';
create table fi_s_sub (id int, v int, content bit varying storage force_inline);
insert into fi_s_sub values (1, 0, cast (repeat ('AA', 16100) as bit varying));
insert into fi_s_sub values (2, 0, cast (repeat ('AA', 100) as bit varying));
create table fi_s_sup (pad bit(1600));
alter table fi_s_sub add superclass fi_s_sup;
select attr_name, data_type, prec, from_class_name from db_attribute where class_name = 'fi_s_sub' order by def_order;
select count (*) from db_direct_super_class where class_name = 'fi_s_sub';
update fi_s_sub set v = v + 1 where id = 1;
select id, v, bit_length (content) / 8 as bytes from fi_s_sub order by id;

evaluate 'Case 3: INHERIT that switches x from bit(8) to bit(1600) is rejected, x keeps bit(8) and the row stays updatable; result = -1397';
create table fi_i_a (x bit(8));
create table fi_i_b (x bit(1600));
create table fi_i_c under fi_i_a, fi_i_b (id int, v int, content bit varying storage force_inline) inherit x of fi_i_a;
insert into fi_i_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table fi_i_c inherit x of fi_i_b;
select attr_name, data_type, prec, from_class_name from db_attribute where class_name = 'fi_i_c' and attr_name = 'x';
update fi_i_c set v = v + 1 where id = 1;
select id, v, bit_length (content) / 8 as bytes from fi_i_c order by id;

evaluate 'Case 4: DROP SUPERCLASS that makes x resolve to bit(1600) is rejected, both superclasses stay and the row stays updatable; result = -1397';
create table fi_d_a (x bit(8));
create table fi_d_b (x bit(1600));
create table fi_d_c under fi_d_a, fi_d_b (id int, v int, content bit varying storage force_inline) inherit x of fi_d_a;
insert into fi_d_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table fi_d_c drop superclass fi_d_a;
select attr_name, data_type, prec, from_class_name from db_attribute where class_name = 'fi_d_c' and attr_name = 'x';
select super_class_name from db_direct_super_class where class_name = 'fi_d_c' order by 1;
update fi_d_c set v = v + 1 where id = 1;
select id, v, bit_length (content) / 8 as bytes from fi_d_c order by id;

evaluate 'Case 5: DROP TABLE of a superclass that makes x of its subclass resolve to bit(1600) is rejected, the superclass stays and the row stays updatable; result = -1397';
create table fi_r_a (x bit(8));
create table fi_r_b (x bit(1600));
create table fi_r_c under fi_r_a, fi_r_b (id int, v int, content bit varying storage force_inline) inherit x of fi_r_a;
insert into fi_r_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
insert into fi_r_c (id, v, content) values (2, 0, cast (repeat ('AA', 100) as bit varying));
drop table fi_r_a;
select count (*) from db_class where class_name = 'fi_r_a';
select attr_name, data_type, prec, from_class_name from db_attribute where class_name = 'fi_r_c' and attr_name = 'x';
update fi_r_c set v = v + 1 where id = 1;
select id, v, bit_length (content) / 8 as bytes from fi_r_c order by id;

evaluate 'Case 6: DROP COLUMN x of a superclass that makes x of its subclass resolve to bit(1600) is rejected and the row stays updatable; result = -1397';
create table fi_c_a (x bit(8));
create table fi_c_b (x bit(1600));
create table fi_c_c under fi_c_a, fi_c_b (id int, v int, content bit varying storage force_inline) inherit x of fi_c_a;
insert into fi_c_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table fi_c_a drop column x;
select attr_name, data_type, prec from db_attribute where class_name = 'fi_c_a' order by def_order;
select attr_name, data_type, prec, from_class_name from db_attribute where class_name = 'fi_c_c' and attr_name = 'x';
update fi_c_c set v = v + 1 where id = 1;
select id, v, bit_length (content) / 8 as bytes from fi_c_c order by id;

evaluate 'Case 7: RENAME COLUMN x of a superclass that makes x of its subclass resolve to bit(1600) is rejected and the row stays updatable; result = -1397';
create table fi_n_a (x bit(8));
create table fi_n_b (x bit(1600));
create table fi_n_c under fi_n_a, fi_n_b (id int, v int, content bit varying storage force_inline) inherit x of fi_n_a;
insert into fi_n_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table fi_n_a rename column x as y;
select attr_name, data_type, prec, from_class_name from db_attribute where class_name = 'fi_n_c' order by def_order;
update fi_n_c set v = v + 1 where id = 1;
select id, v, bit_length (content) / 8 as bytes from fi_n_c order by id;

-- Cases 8 and 9 reuse the tables of Cases 2 and 5 without their large rows; the rows with 100-byte values stay.
evaluate 'Case 8: without the large row, the ADD SUPERCLASS that Case 2 rejected is accepted and the row stays updatable; result = pad added';
delete from fi_s_sub where id = 1;
alter table fi_s_sub add superclass fi_s_sup;
select attr_name, data_type, prec, from_class_name from db_attribute where class_name = 'fi_s_sub' order by def_order;
update fi_s_sub set v = v + 1 where id = 2;
select id, v, bit_length (content) / 8 as bytes from fi_s_sub order by id;

evaluate 'Case 9: without the large row, the DROP TABLE that Case 5 rejected is accepted and x resolves to bit(1600); result = x from fi_r_b';
delete from fi_r_c where id = 1;
drop table fi_r_a;
select attr_name, data_type, prec, from_class_name from db_attribute where class_name = 'fi_r_c' and attr_name = 'x';
update fi_r_c set v = v + 1 where id = 2;
select id, v, bit_length (content) / 8 as bytes from fi_r_c order by id;

evaluate 'Case 10: DROP TABLE of the superclass together with the subclass that cannot hold the wider column is accepted; result = only fi_m_b left';
create table fi_m_a (x bit(8));
create table fi_m_b (x bit(1600));
create table fi_m_c under fi_m_a, fi_m_b (id int, v int, content bit varying storage force_inline) inherit x of fi_m_a;
insert into fi_m_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
drop table fi_m_a, fi_m_c;
select class_name from db_class where class_name in ('fi_m_a', 'fi_m_b', 'fi_m_c') order by 1;

-- The int column alone fits the large row; the INHERIT in the same ALTER switches x to bit(1600) after the ADD COLUMN.
evaluate 'Case 11: ADD COLUMN z with INHERIT x of the bit(1600) superclass is rejected, z is not added, x keeps bit(8) and the row stays updatable; result = -1397';
create table fi_w_a (x bit(8));
create table fi_w_b (x bit(1600));
create table fi_w_c under fi_w_a, fi_w_b (id int, v int, content bit varying storage force_inline) inherit x of fi_w_a;
insert into fi_w_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
insert into fi_w_c (id, v, content) values (2, 0, cast (repeat ('AA', 100) as bit varying));
alter table fi_w_c add column z int inherit x of fi_w_b;
select attr_name, data_type, prec, from_class_name from db_attribute where class_name = 'fi_w_c' and attr_name in ('x', 'z') order by attr_name;
update fi_w_c set v = v + 1 where id = 1;
select id, v, bit_length (content) / 8 as bytes from fi_w_c order by id;

-- Case 12 reuses the tables of Case 11 without the large row; the row with the 100-byte value stays.
evaluate 'Case 12: without the large row, the ADD COLUMN with INHERIT that Case 11 rejected is accepted; result = z added and x from fi_w_b';
delete from fi_w_c where id = 1;
alter table fi_w_c add column z int inherit x of fi_w_b;
select attr_name, data_type, prec, from_class_name from db_attribute where class_name = 'fi_w_c' and attr_name in ('x', 'z') order by attr_name;
update fi_w_c set v = v + 1, z = 7 where id = 2;
select id, v, z, bit_length (content) / 8 as bytes from fi_w_c order by id;

-- A class attribute is kept with the class, not in its rows; the INHERIT in the same ALTER switches x to bit(1600).
-- attr_type in db_attribute is CLASS for a class attribute and INSTANCE for a column.
evaluate 'Case 13: ADD CLASS ATTRIBUTE ca with INHERIT x of the bit(1600) superclass is rejected, ca is not added, x keeps bit(8) and the row stays updatable; result = -1397';
create table fi_k_a (x bit(8));
create table fi_k_b (x bit(1600));
create table fi_k_c under fi_k_a, fi_k_b (id int, v int, content bit varying storage force_inline) inherit x of fi_k_a;
insert into fi_k_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
insert into fi_k_c (id, v, content) values (2, 0, cast (repeat ('AA', 100) as bit varying));
alter table fi_k_c add class attribute ca int inherit x of fi_k_b;
select attr_name, attr_type, data_type, prec, from_class_name from db_attribute where class_name = 'fi_k_c' and attr_name in ('ca', 'x') order by attr_name;
update fi_k_c set v = v + 1 where id = 1;
select id, v, bit_length (content) / 8 as bytes from fi_k_c order by id;

-- Case 14 reuses the tables of Case 13 without the large row; the row with the 100-byte value stays.
evaluate 'Case 14: without the large row, the ADD CLASS ATTRIBUTE with INHERIT that Case 13 rejected is accepted; result = ca added and x from fi_k_b';
delete from fi_k_c where id = 1;
alter table fi_k_c add class attribute ca int inherit x of fi_k_b;
select attr_name, attr_type, data_type, prec, from_class_name from db_attribute where class_name = 'fi_k_c' and attr_name in ('ca', 'x') order by attr_name;
update fi_k_c set v = v + 1 where id = 2;
select id, v, bit_length (content) / 8 as bytes from fi_k_c order by id;

drop table fi_add, fi_s_sub, fi_s_sup, fi_i_c, fi_i_a, fi_i_b, fi_d_c, fi_d_a, fi_d_b, fi_r_c, fi_r_b;
drop table fi_c_c, fi_c_a, fi_c_b, fi_n_c, fi_n_a, fi_n_b, fi_m_b, fi_w_c, fi_w_a, fi_w_b;
drop table fi_k_c, fi_k_a, fi_k_b;
