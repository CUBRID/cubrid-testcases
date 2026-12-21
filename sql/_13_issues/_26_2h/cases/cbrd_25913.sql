/**
 *  This test case verifies CBRD-25913: a collection in the USING clause of EXECUTE accepts a subquery
 *
 *  The arguments of the USING clause are not compiled, so a subquery cannot run there, and the
 *  parser refuses one that is written as an argument. An element of a collection is an expression,
 *  though, and a subquery inside a collection passed the parser. The statement then returned a
 *  value, failed with an error that has no message, or ended with a segmentation fault when the
 *  subquery read a table. The parser now refuses a USING clause that holds a subquery at any
 *  depth, as a syntax error.
 *
 *  p1 and p2 return the row of t1 whose value is in every bound collection, so a statement that
 *  runs shows that its collections were bound.
 *
 *  t1 (c1)    (1)
 *
 *  Coverage:
 *    Case 1:  a collection without a subquery binds, whether it holds a value, two values, or a
 *             parenthesized value, is written with SET, or is each of two arguments
 *    Case 2:  a subquery in the collection of the only argument is refused, whether it is
 *             parenthesized, converted with SET, or reads a table
 *    Case 3:  the same subqueries in the collection of the second argument are refused
 *    Case 4:  a subquery in the collection of the first of two arguments is refused
 *    Case 5:  a subquery inside an expression or a function argument of an element is refused
 *    Case 6:  a subquery written as an argument, outside a collection, is refused as before
 */

drop table if exists t1;

create table t1 (c1 int);
insert into t1 values (1);

prepare p1 from 'select c1 from t1 where c1 in ?';
prepare p2 from 'select c1 from t1 where c1 in ? and c1 in ?';


evaluate 'Case 1: a collection without a subquery binds';
execute p1 using {1};
execute p1 using {1, 2};
execute p1 using set{1, 2};
execute p1 using {(1)};
execute p2 using {(1)}, {(1)};


evaluate 'Case 2: a subquery in the collection of the only argument is refused; result = a syntax error';
execute p1 using {(select 1)};
execute p1 using {set (select 1)};
execute p1 using {(select 1 from t1)};


evaluate 'Case 3: the same subqueries in the collection of the second argument are refused; result = a syntax error';
execute p2 using {(1)}, {(select 1)};
execute p2 using {(1)}, {set (select 1)};
execute p2 using {(1)}, {(select 1 from t1)};


evaluate 'Case 4: a subquery in the collection of the first of two arguments is refused; result = a syntax error';
execute p2 using {(select 1)}, {(1)};


evaluate 'Case 5: a subquery inside an expression or a function argument of an element is refused; result = a syntax error';
execute p1 using {1 + (select 1)};
execute p1 using {abs((select 1))};


evaluate 'Case 6: a subquery written as an argument, outside a collection, is refused as before; result = a syntax error';
execute p1 using (select 1);


deallocate prepare p1;
deallocate prepare p2;
drop table t1;
