/**
 *  This test case verifies CBRD-28532: a self-referencing foreign key in
 *  CREATE TABLE is checked against the primary key the same way ALTER TABLE
 *  checks it.
 *
 *  Inside CREATE TABLE the class is not created yet, so every column of the
 *  primary key and every referenced column had the same unassigned id, and the
 *  first referenced column matched every primary key column. CREATE TABLE then
 *  accepted a non-key referenced column, stored the columns of a composite
 *  foreign key in another order, and did not compare the type and collation of
 *  the second column pair.
 *  The fix matches the columns themselves.
 *
 *  Each refused CREATE TABLE is followed by a count of the table in db_class,
 *  and each refused ALTER TABLE by a count of its foreign keys in db_index.
 *
 *  Coverage:
 *    Case 1:  CREATE TABLE with a table-level foreign key to a non-key column fails with -920
 *    Case 2:  CREATE TABLE with a column-level REFERENCES to a non-key column fails with -920
 *    Case 3:  ALTER TABLE adding a foreign key to a non-key column fails with -920
 *    Case 4:  CREATE TABLE stores a composite foreign key that pairs x with b and y with c
 *    Case 5:  a row that refers to an existing parent row is inserted
 *    Case 6:  ALTER TABLE stores a composite foreign key that pairs x with b and y with c
 *    Case 7:  CREATE TABLE with an INTEGER column referencing a VARCHAR key column fails with -921
 *    Case 8:  ALTER TABLE with an INTEGER column referencing a VARCHAR key column fails with -921
 *    Case 9:  CREATE TABLE with a column referencing a key column of another collation fails with -921
 *    Case 10: CREATE TABLE stores a three-column foreign key that pairs f1 with p1, f2 with p2 and f3 with p3
 *    Case 11: CREATE TABLE stores a foreign key (b, c) that overlaps the primary key (a, b) and pairs b with a and c with b
 */

drop table if exists t28532_1, t28532_2, t28532_3, t28532_4, t28532_6, t28532_7, t28532_8, t28532_9, t28532_10, t28532_11;


evaluate 'Case 1: CREATE TABLE with a table-level foreign key to a non-key column fails with -920';
create table t28532_1 (b int primary key, a int, foreign key (a) references t28532_1 (a));
select count(*) from db_class where class_name = 't28532_1';


evaluate 'Case 2: CREATE TABLE with a column-level REFERENCES to a non-key column fails with -920';
create table t28532_2 (b int primary key, a int references t28532_2 (a));
select count(*) from db_class where class_name = 't28532_2';


evaluate 'Case 3: ALTER TABLE adding a foreign key to a non-key column fails with -920';
create table t28532_3 (b int primary key, a int);
alter table t28532_3 add foreign key (a) references t28532_3 (a);
select count(*) from db_index where class_name = 't28532_3' and is_foreign_key = 'YES';


evaluate 'Case 4: CREATE TABLE stores a composite foreign key that pairs x with b and y with c';
create table t28532_4 (b int, c varchar(10), x int, y varchar(10), primary key (b, c), foreign key (x, y) references t28532_4 (b, c));
show create table t28532_4;


evaluate 'Case 5: a row that refers to an existing parent row is inserted';
-- Case 5 inserts into t28532_4, the table that Case 4 created
insert into t28532_4 values (1, 'one', null, null);
insert into t28532_4 values (2, 'two', 1, 'one');
select b, c, x, y from t28532_4 order by b, c;


evaluate 'Case 6: ALTER TABLE stores a composite foreign key that pairs x with b and y with c';
create table t28532_6 (b int, c varchar(10), x int, y varchar(10), primary key (b, c));
alter table t28532_6 add foreign key (x, y) references t28532_6 (b, c);
show create table t28532_6;


evaluate 'Case 7: CREATE TABLE with an INTEGER column referencing a VARCHAR key column fails with -921';
create table t28532_7 (b int, c varchar(10), x int, y int, primary key (b, c), foreign key (x, y) references t28532_7 (b, c));
select count(*) from db_class where class_name = 't28532_7';


evaluate 'Case 8: ALTER TABLE with an INTEGER column referencing a VARCHAR key column fails with -921';
create table t28532_8 (b int, c varchar(10), x int, y int, primary key (b, c));
alter table t28532_8 add foreign key (x, y) references t28532_8 (b, c);
select count(*) from db_index where class_name = 't28532_8' and is_foreign_key = 'YES';


evaluate 'Case 9: CREATE TABLE with a column referencing a key column of another collation fails with -921';
create table t28532_9 (b int, c varchar(10) collate utf8_bin, x int, y varchar(10) collate utf8_en_ci, primary key (b, c), foreign key (x, y) references t28532_9 (b, c));
select count(*) from db_class where class_name = 't28532_9';


evaluate 'Case 10: CREATE TABLE stores a three-column foreign key that pairs f1 with p1, f2 with p2 and f3 with p3';
create table t28532_10 (p1 int, p2 varchar(10), p3 date, f1 int, f2 varchar(10), f3 date, primary key (p1, p2, p3), foreign key (f3, f1, f2) references t28532_10 (p3, p1, p2));
show create table t28532_10;


evaluate 'Case 11: CREATE TABLE stores a foreign key (b, c) that overlaps the primary key (a, b) and pairs b with a and c with b';
create table t28532_11 (a int, b int, c int, primary key (a, b), foreign key (b, c) references t28532_11 (a, b));
show create table t28532_11;


drop table if exists t28532_1, t28532_2, t28532_3, t28532_4, t28532_6, t28532_7, t28532_8, t28532_9, t28532_10, t28532_11;
