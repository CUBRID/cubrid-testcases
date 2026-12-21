/**
 *  This test case verifies CBRD-27280: INVISIBLE given to a class attribute by
 *  ALTER ... MODIFY/CHANGE CLASS ATTRIBUTE is ignored without an error
 *
 *  Visibility can be set only on a normal attribute. CREATE and ADD CLASS ATTRIBUTE
 *  already rejected it for a CLASS or SHARED attribute, but MODIFY and CHANGE answered
 *  success, applied the rest of the clause, and dropped the visibility.
 *  The fix rejects INVISIBLE and VISIBLE on MODIFY and CHANGE of a CLASS or SHARED
 *  attribute. Only the catalog tells a MODIFY or CHANGE attribute of which kind it
 *  is, so this check runs when the statement runs, and its error code differs from
 *  that of CREATE and ADD in Case 5, which fail when they are parsed.
 *
 *  The answer file shows only the error code, so each rejected case is followed by
 *  a catalog query that shows the attribute as it was before the statement.
 *  Every case reads the table that the setup creates, and no rejected statement changes it.
 *
 *  Coverage:
 *    Case 1:  MODIFY CLASS ATTRIBUTE with INVISIBLE and a new type fails and keeps the type
 *    Case 2:  CHANGE CLASS ATTRIBUTE with INVISIBLE fails and keeps the name and the type
 *    Case 3:  MODIFY CLASS ATTRIBUTE with VISIBLE fails, with the same type and with a new type
 *    Case 4:  MODIFY and CHANGE of a SHARED attribute without the SHARED keyword fail with INVISIBLE or VISIBLE
 *    Case 5:  CREATE, ADD CLASS ATTRIBUTE, and MODIFY with SHARED fail with INVISIBLE as before
 *    Case 6:  the value of the class attribute and the table definition are kept
 *    Case 7:  MODIFY CLASS ATTRIBUTE without visibility and INVISIBLE or VISIBLE on a normal attribute succeed
 */

-- t2 and t3 are dropped here and at the end so that Case 5 sees only what its CREATE statements leave
drop table if exists t, t2, t3;
create table t (a int, b int, sa varchar(100) shared 'x', class ca varchar(100));
update class t set ca = 'v';

evaluate 'Case 1: MODIFY CLASS ATTRIBUTE with INVISIBLE and a new type fails and keeps the type';
alter table t modify class attribute ca varchar(200) invisible;
select attr_name, attr_type, data_type, prec, is_invisible from db_attribute where class_name = 't' order by attr_type, def_order;

evaluate 'Case 2: CHANGE CLASS ATTRIBUTE with INVISIBLE fails and keeps the name and the type';
alter table t change class attribute ca ca varchar(300) invisible;
alter table t change class attribute ca ca2 varchar(100) invisible;
select attr_name, attr_type, data_type, prec, is_invisible from db_attribute where class_name = 't' order by attr_type, def_order;

-- the statement with the same type and VISIBLE changes nothing else, so it checks that the rejection
-- does not depend on any other change in the clause
evaluate 'Case 3: MODIFY CLASS ATTRIBUTE with VISIBLE fails, with the same type and with a new type';
alter table t modify class attribute ca varchar(100) visible;
alter table t modify class attribute ca varchar(200) visible;
select attr_name, attr_type, data_type, prec, is_invisible from db_attribute where class_name = 't' order by attr_type, def_order;

evaluate 'Case 4: MODIFY and CHANGE of a SHARED attribute without the SHARED keyword fail with INVISIBLE or VISIBLE';
alter table t modify sa varchar(100) invisible;
alter table t change sa sa varchar(100) invisible;
alter table t modify sa varchar(100) visible;
alter table t change sa sa varchar(200) visible;
select attr_name, attr_type, data_type, prec, is_invisible from db_attribute where class_name = 't' order by attr_type, def_order;

evaluate 'Case 5: CREATE, ADD CLASS ATTRIBUTE, and MODIFY with SHARED fail with INVISIBLE as before';
create table t2 (a int, class cb varchar(100) invisible);
create table t3 (a int, sb int shared 1 invisible);
alter table t add class attribute cb varchar(100) invisible;
alter table t modify sa varchar(100) shared 'x' invisible;
select class_name from db_class where class_name in ('t2', 't3') order by class_name;
select attr_name, attr_type, data_type, prec, is_invisible from db_attribute where class_name = 't' order by attr_type, def_order;

evaluate 'Case 6: the value of the class attribute and the table definition are kept';
select ca from class t;
show create table t;

evaluate 'Case 7: MODIFY CLASS ATTRIBUTE without visibility and INVISIBLE or VISIBLE on a normal attribute succeed';
alter table t modify class attribute ca varchar(200);
alter table t modify b int invisible;
select attr_name, attr_type, data_type, prec, is_invisible from db_attribute where class_name = 't' order by attr_type, def_order;
alter table t change b b int visible;
select attr_name, attr_type, data_type, prec, is_invisible from db_attribute where class_name = 't' order by attr_type, def_order;
select ca from class t;

drop table if exists t, t2, t3;
