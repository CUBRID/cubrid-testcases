/**
 *  This test case verifies CBRD-28643: a term TRUE on the NULL-padded row of an outer join, pushed into the derived
 *  table on that side, left the padded rows in the result
 *
 *  A WHERE term on the outer-joined derived table is copied into it when it cannot be TRUE on the row the outer
 *  join pads with NULL, and it is kept in the main query as well. The check went by a list of operators, which misses
 *  (x.b IS NOT NULL) IS FALSE: x.b IS NOT NULL is FALSE, not NULL, on that row. Pushed, the term emptied the
 *  derived table, and the outer join padded every row of the other side with NULL, which the term then took. The
 *  fix pushes a term only when it is proved not TRUE on the padded row.
 *
 *  Coverage:
 *    Case 1: RIGHT OUTER JOIN with the derived table on the NULL-padded side (2 rows before the fix, 0 after)
 *    Case 2: LEFT OUTER JOIN with a derived table that is not merged (DISTINCT)
 *    Case 3: other terms TRUE on the padded row - NOT (x.b IS NOT NULL), (x.b = 'x') IS NOT TRUE, x.b IS NULL
 *    Case 4: terms that reject the padded row, which are still pushed - x.b = 'x', (x.b IS NOT NULL) IS TRUE
 *    Case 5: the plans over a derived table that is not merged (DISTINCT) - x.b = 'x' is pushed into it, and
 *            (x.b IS NOT NULL) IS FALSE stays in the main query
 */

drop table if exists t_28643;

create table t_28643 (a int, b varchar(5) not null);
insert into t_28643 values (1, 'x'), (2, 'y');

evaluate 'Case 1: RIGHT OUTER JOIN with the derived table on the NULL-padded side';
select count(*) from (select b from t_28643) x right outer join t_28643 y on 1 = 1 where (x.b is not null) is false;
select y.a, x.b from (select b from t_28643) x right outer join t_28643 y on 1 = 1 where (x.b is not null) is false
 order by 1;

evaluate 'Case 2: LEFT OUTER JOIN with a derived table that is not merged';
select count(*) from t_28643 y left outer join (select distinct b from t_28643) x on 1 = 1
 where (x.b is not null) is false;

evaluate 'Case 3: other terms TRUE on the padded row';
select count(*) from (select b from t_28643) x right outer join t_28643 y on 1 = 1 where not (x.b is not null);
select count(*) from (select b from t_28643) x right outer join t_28643 y on 1 = 1 where (x.b = 'x') is not true;
select count(*) from (select b from t_28643) x right outer join t_28643 y on 1 = 1 where x.b is null;

evaluate 'Case 4: terms that reject the padded row';
select count(*) from (select b from t_28643) x right outer join t_28643 y on 1 = 1 where x.b = 'x';
select count(*) from (select b from t_28643) x right outer join t_28643 y on 1 = 1 where (x.b is not null) is true;

evaluate 'Case 5: the plans over a derived table that is not merged';
--@queryplan
select count(*) from t_28643 y left outer join (select distinct b from t_28643) x on 1 = 1 where x.b = 'x';
--@queryplan
select count(*) from t_28643 y left outer join (select distinct b from t_28643) x on 1 = 1
 where (x.b is not null) is false;

drop table t_28643;
