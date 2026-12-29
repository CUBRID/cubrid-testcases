/**
 *  This test case verifies CBRD-26631: COLLECTION_TO_STRING and
 *  information_schema.partitions.partition_description
 *
 *  COLLECTION_TO_STRING prints a SET, MULTISET or SEQUENCE as one VARCHAR in
 *  braces, with elements joined by a comma and a space, string elements in
 *  single quotes, NULL elements as NULL, and no limit on the element count.
 *  partition_description of information_schema.partitions is a string built
 *  with it for RANGE and LIST partitions and NULL for HASH partitions.
 *
 *  Coverage:
 *    Case 1:  a SET of integers prints in braces with comma and space
 *    Case 2:  a NULL argument returns NULL
 *    Case 3:  an integer or a string argument fails with a type error
 *    Case 4:  string elements are quoted and a SET prints them sorted
 *    Case 5:  an empty SET prints braces and a NULL element prints NULL
 *    Case 6:  a MULTISET keeps duplicates and a SEQUENCE keeps its order
 *    Case 7:  a SEQUENCE of 12 elements prints all 12
 *    Case 8:  the same collections read from table columns print the same
 *    Case 9:  the result type is VARCHAR
 *    Case 10: RANGE partitions print their bounds with NULL for the open end
 *    Case 11: LIST partitions print their quoted values in definition order
 *    Case 12: HASH partitions print NULL
 *    Case 13: partition_description is a VARCHAR column
 *    Case 14: a PL/CSQL function that calls COLLECTION_TO_STRING compiles
 *    Case 15: a CHAR element prints in quotes with its trailing blanks
 *    Case 16: an empty string element prints as two quotes
 */

evaluate 'Case 1: a SET of integers prints in braces with comma and space';
select collection_to_string(set{1, 2, 3});

evaluate 'Case 2: a NULL argument returns NULL';
select collection_to_string(null);

evaluate 'Case 3: an integer or a string argument fails with a type error';
select collection_to_string(1);
select collection_to_string('abc');

evaluate 'Case 4: string elements are quoted and a SET prints them sorted';
select collection_to_string(set{'Seoul', 'Busan'});

evaluate 'Case 5: an empty SET prints braces and a NULL element prints NULL';
select collection_to_string(set{});
select collection_to_string(sequence{1, null, 3});

evaluate 'Case 6: a MULTISET keeps duplicates and a SEQUENCE keeps its order';
select collection_to_string(multiset{1, 1, 2});
select collection_to_string(sequence{3, 1, 2});

-- 12 elements: more than the 10 that the old default limit printed
evaluate 'Case 7: a SEQUENCE of 12 elements prints all 12';
select collection_to_string(sequence{1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12});

-- Case 8 runs the values of Cases 2 and 4 to 7 from columns: a column is
-- converted on the server, a literal on the client
drop table if exists t_coll;
create table t_coll (id int primary key, s set(varchar(10)), m multiset(int), q sequence(int));
insert into t_coll values (1, {'Seoul', 'Busan'}, {1, 1, 2}, {3, 1, 2});
insert into t_coll values (2, {}, {1, 2, 3}, {1, null, 3});
insert into t_coll values (3, null, null, {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12});

evaluate 'Case 8: the same collections read from table columns print the same';
select id, collection_to_string(s), collection_to_string(m), collection_to_string(q) from t_coll order by id;

evaluate 'Case 9: the result type is VARCHAR; result = STRING';
drop table if exists t_coll_type;
create table t_coll_type as select collection_to_string(q) as c from t_coll;
select attr_name, data_type, prec from db_attribute where class_name = 't_coll_type' order by attr_name;

drop table if exists t_range, t_list, t_hash;
create table t_range (a int) partition by range (a) (partition p_low values less than (100), partition p_high values less than maxvalue);
create table t_list (city varchar(10)) partition by list (city) (partition p_south values in ('Seoul', 'Busan'), partition p_north values in ('Pyongyang'));
create table t_hash (a int) partition by hash (a) partitions 2;

evaluate 'Case 10: RANGE partitions print their bounds with NULL for the open end';
select table_name, partition_name, partition_method, partition_description from information_schema.partitions where table_schema = 'DBA' and table_name = 't_range' order by partition_name;

evaluate 'Case 11: LIST partitions print their quoted values in definition order';
select table_name, partition_name, partition_method, partition_description from information_schema.partitions where table_schema = 'DBA' and table_name = 't_list' order by partition_name;

evaluate 'Case 12: HASH partitions print NULL';
select table_name, partition_name, partition_method, partition_description from information_schema.partitions where table_schema = 'DBA' and table_name = 't_hash' order by partition_name;

evaluate 'Case 13: partition_description is a VARCHAR column; result = STRING';
select attr_name, data_type, prec from db_attribute where class_name = 'partitions' and owner_name = 'INFORMATION_SCHEMA' and attr_name = 'partition_description';

evaluate 'Case 14: a PL/CSQL function that calls COLLECTION_TO_STRING compiles; result = NULL';
-- PL/CSQL has no collection type, so the function passes NULL
create or replace function f_coll_to_string return varchar as
begin
  return collection_to_string(null);
end;
select f_coll_to_string();

drop table if exists t_coll_str;
create table t_coll_str (c set(char(5)), v sequence(varchar(10)));
insert into t_coll_str values ({'ab', 'cd'}, {'', 'a'});

evaluate 'Case 15: a CHAR element prints in quotes with its trailing blanks';
select collection_to_string(set{cast('ab' as char(5)), cast('cd' as char(5))});
select collection_to_string(c) from t_coll_str;

evaluate 'Case 16: an empty string element prints as two quotes';
select collection_to_string(sequence{'', 'a'});
select collection_to_string(v) from t_coll_str;

drop function f_coll_to_string;
drop table t_coll, t_coll_type, t_range, t_list, t_hash, t_coll_str;
