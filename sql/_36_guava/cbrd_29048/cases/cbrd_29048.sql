/**
 *  This test case verifies CBRD-29048: SHOW COLUMNS prints the types of a collection column in alphabetical order
 *
 *  Before the fix, the sort took the last type that is smaller than the first one instead of the smallest one, so
 *  the order was wrong for some lists of three or more types.
 *
 *  Coverage:
 *    Case 1:  SET, MULTISET and SEQUENCE of three to five types, given in an order that the old sort did not finish,
 *             print their types in alphabetical order
 *    Case 2:  the same types given in another order print the same text as case 1
 */

drop table if exists t_order;

evaluate 'Case 1: the types of each collection are in alphabetical order';
create table t_order (
  c1 set (varchar (10), bigint, integer),
  c2 multiset (varchar (10), double, bigint, integer),
  c3 sequence (varchar (10), bigint, date, integer, double)
);
show columns from t_order;
drop table t_order;

evaluate 'Case 2: the same types given in another order print the same text as case 1';
create table t_order (
  c1 set (integer, bigint, varchar (10)),
  c2 multiset (bigint, integer, double, varchar (10)),
  c3 sequence (double, integer, date, bigint, varchar (10))
);
show columns from t_order;
drop table t_order;
