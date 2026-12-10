/**
 *  This test case verifies CBRD-28802: a serial row write that does not replicate logs only the bytes it changes
 *
 *  A NEXT VALUE without cache and the reservation of a cache block write the _db_serial row in place, redo-only.
 *  When nothing replicates, they now log only the bytes that change and open no system operation, and a write
 *  that changes the length of the row is logged whole. SQL output does not show the log, so these cases check
 *  that the values stay right on rows that the whole-row log made large (a comment of 400 characters), across
 *  the digit boundaries where the row grows or shrinks, and across a rollback, which never undid these writes.
 *  The log records and restart recovery are checked by the shell TC of the issue, and a build without the change
 *  prints the same answer file.
 *
 *  Cases 1 and 2 store the values they draw in a table before they read them: a query that reads NEXT_VALUE
 *  through a derived table more than once draws a value for each read.
 *
 *  Coverage:
 *    Case 1:  a NOCACHE serial with a long comment issues 20000 distinct values from 1 to 20000
 *    Case 2:  serials that cross 99 to 100, 10^12 - 1 to 10^12 and 100 to 99 issue each value once and go on
 *    Case 3:  at READ COMMITTED, values issued in a transaction that rolls back stay issued, with and without cache
 *    Case 4:  the same at REPEATABLE READ
 *    Case 5:  the same at SERIALIZABLE
 *    Case 6:  at READ COMMITTED, ALTER SERIAL, NEXT_VALUE and a rollback in one transaction: the value stays issued, the
 *             increment returns
 *    Case 7:  the same at REPEATABLE READ
 *    Case 8:  the same at SERIALIZABLE
 *    Case 9:  an AUTO_INCREMENT column fills 1000 rows with the ids 1 to 1000
 */

drop table if exists t28802;
drop table if exists v28802;
drop table if exists ai28802;
drop serial if exists s28802_1;
drop serial if exists s28802_2a;
drop serial if exists s28802_2b;
drop serial if exists s28802_2c;
drop serial if exists s28802_3a;
drop serial if exists s28802_3b;
drop serial if exists s28802_4;
create table t28802 (i int);
insert into t28802 select rownum from db_class a, db_class b, db_class c limit 20000;
create table v28802 (c int, n numeric (38));
commit;

evaluate 'Case 1: a NOCACHE serial with a 400-character comment issues 20000 distinct values; result = 20000 20000 1 20000, current_val 20000';
create serial s28802_1 nocache comment 'UkGD2bnuHwN38LvqkG206GSNPW61NrGVDVk3r4tpj1xDojQkuAoJWZ556YgKbcetmwUFdHbcil95aig1AhBwM6r8Hnbu7pL56r4LvFWde3qWdORoVwXwIOL6PqQtXF0QlhAAN7ZFa0z2DMI3X0nSoJvvosrURSUvXqkfUcOkNnsN6bEq4Ojy0ZAlpYkbV6M9JOTuLmWEdYLcewl4nUHPJJEYpzRfTpLasn7vCb3DiqBRvRx7ZOEq7RuuB4ml29R8WZ6ua611rkoN6VprTWvsNeYS66QWIPPtRt3Z1KtD9lj1R0RN0PYKztv4tlVx0tyklBb0GpfGP9x4ljrCaKqHeZf9NJa1yFOq9ralzuiqYFOq8Yb9cha0VUDveCzPOkxmnvC8Jf6YkEBMfarW';
insert into v28802 select 1, s28802_1.next_value from t28802;
select count(*), count(distinct n), min(n), max(n) from v28802 where c = 1;
select current_val from db_serial where name = 's28802_1';
commit;

evaluate 'Case 2: serials cross 99 to 100, 10^12 - 1 to 10^12 and 100 to 99; result = 10 distinct values each, then 105, 1000000000005 and 94';
create serial s28802_2a start with 95 nocache comment 'R2UnEb7SpOnFhJjK6FFVvLAr07UfONyhbWuvklXs9O8tEKBdPhAUvXygzZT6woL4QrIF3Jv4yH32OoaVuJt2iMu9rgUxlB5JhbAaC0aJZ556SnQEVUDUfmN5VD45gZDAmM1jGrrY9n3S9YqQqlPdmKxhKnyeuXowkAQvZeUiqszD2OZkwc1vOLyGrWwcZGS1QaIGkuG36SegDz86PEcyIDtWIGwRXjAZnXViZL78GSwHG1ghdrsyRI9KU1jlYiyICSqQuiWGrfnxZs8ZjLEQA34HprSxSPIKDHT3PZXLN8QTjjp5AmwAQ8CFdAcGCky7qqs1Ea9Cr930RWM1UpDjWByEcWedaUNBZkllQ0nfteDNxxz1BVIBN67BMgLfvQH3jWqFPiPRJmkwgu1c';
create serial s28802_2b start with 999999999995 nocache;
create serial s28802_2c start with 104 increment by -1 minvalue 1 nocache comment 'RmGDBVt6gFWPQb4FUPrnjbuMfi76ozvJLEoxoIocDYl1Pl07RltuKK7CRcYhOn0B2ReoAgPrlasl5nsIBhcR5wxrutnL2RyKnf4bwzjVqBm79YH3ZYaenJQwKuiYP6iCxaI7lDvKdH0e6CLZ4KJF7pkyTbNLZxxMi7onWVtgJts0vobkLg9TRKet3Gt0sCgLz3PUEWpTWLEUNX7DrEQ9bS3c0dKjEvuYY46eWyzHDnIT4Ur8xhjsiAqn4n4bV2nhpB8VOTOAUWYebBRIcok0fZBp5wEWMVuh2uXAAiwpvVYP6HUIjMOBrWFteiLgiiZZob66rUw4XMbLqXmsDqKMPA9lP2JSgjNDKyiYmPYRswVj6ym7O0nbCJ3pOOcMFuC1iypThq7hJnzko4lA';
insert into v28802 select 21, s28802_2a.next_value from t28802 where i <= 10;
insert into v28802 select 22, s28802_2b.next_value from t28802 where i <= 10;
insert into v28802 select 23, s28802_2c.next_value from t28802 where i <= 10;
select c, count(distinct n), min(n), max(n) from v28802 where c in (21, 22, 23) group by c order by c;
select s28802_2a.next_value, s28802_2b.next_value, s28802_2c.next_value from db_root;
commit;

-- Cases 3 to 5 and Cases 6 to 8 run at READ COMMITTED, REPEATABLE READ and SERIALIZABLE in turn and go on from the
-- values of the level before; serial values and the rollback of ALTER SERIAL do not depend on the snapshot.
-- s28802_3b caches 2 values, so the first NEXT_VALUE at each level reserves a block inside the transaction that rolls
-- back. The db_serial view shows the value the cache issued, so Cases 3 to 5 read the _db_serial class, which holds the
-- current_val that the reservation wrote. Each level prints the isolation level that took effect.
create serial s28802_3a nocache comment 'U2mwpHu2FbCiMAXpTNESrWsmunaowQJwpX8kmfQMSTZ9XqbDNjTJJzSjjYUSKe9drCMFeQXaMiNgSTVGOjwWHTOQEmttAdb4aF61j1prUY50gPe7LMmvsQbYEP1Pwf4Ka30CXpy0AX4Jj0qe8sGhtucIUxa6ZGXbAOj6fhFwDezQ8AfZcc6O5iG5iDKnkqxTuMenAOZxcZO5Dd63EVyTh3Pn3F3jAplcTug4xVfrayWSBbdK0q1mhUJJXzI28cpZ2mzVGFOYD8SB01njPFuczyLidAOnFi5UFAqq8Jjp3wuX9O2gc9HMiCOcTmWC1ycDVZnacaa0RL89lnBRb7phA17Fvi368oCMH8EgrnUJ8yXhp8TsBoAHBTWhUAnZ2cC4SwaWmemyjsG0drRW';
create serial s28802_3b cache 2 comment 'KVFf1zAx2Brfsw7ukjgSvyRx9UkY1YDXlSHrZVaedRdXQ6Yu3BY3mi9DaBfjWezDKXh9WHjVVW52OABMTyi4TVUSr55hZB5MT8F3ZOMzFrPWPRHtcSrQZRLlC0gJL2Th2utHzXRV0qPyNIL5s7NZFHa0gdqe2i63LgZQfL2xEUBprKfXzyaJLWWwwbXTBoepiqXDPUKcgdV1jPvWW4Fbjlj0RpWEZ0R6BEaeSRSxTqaxvyfMtuA1gVADH0prl7VXnXeGq8j69brmvsWvQ9jSaIw1PAPft3OO9it00I4Y04UEkKNWuJW7TYNUl2b3I4MAP9XmJxqztDuCj0QGOX82ZKCHHpypJ2K1RS7qDyYYrU7wr4Y4MOUbZ0HrpRODf68KkP3IwgHKDGnTWlCV';
commit;

evaluate 'Case 3: at READ COMMITTED, values issued in a transaction that rolls back stay issued; result = level 4, 1 1, then 2 2 after the rollback, current_val 2 for both serials';
set transaction isolation level read committed;
get transaction isolation level into :iso;
select :iso;
autocommit off;
select s28802_3a.next_value, s28802_3b.next_value from db_root;
rollback;
select s28802_3a.next_value, s28802_3b.next_value from db_root;
commit;
autocommit on;
select name, current_val from _db_serial where name in ('s28802_3a', 's28802_3b') order by name;

evaluate 'Case 4: at REPEATABLE READ, values issued in a transaction that rolls back stay issued; result = level 5, 3 3, then 4 4 after the rollback, current_val 4 for both serials';
set transaction isolation level repeatable read;
get transaction isolation level into :iso;
select :iso;
autocommit off;
select s28802_3a.next_value, s28802_3b.next_value from db_root;
rollback;
select s28802_3a.next_value, s28802_3b.next_value from db_root;
commit;
autocommit on;
select name, current_val from _db_serial where name in ('s28802_3a', 's28802_3b') order by name;

evaluate 'Case 5: at SERIALIZABLE, values issued in a transaction that rolls back stay issued; result = level 6, 5 5, then 6 6 after the rollback, current_val 6 for both serials';
set transaction isolation level serializable;
get transaction isolation level into :iso;
select :iso;
autocommit off;
select s28802_3a.next_value, s28802_3b.next_value from db_root;
rollback;
select s28802_3a.next_value, s28802_3b.next_value from db_root;
commit;
autocommit on;
select name, current_val from _db_serial where name in ('s28802_3a', 's28802_3b') order by name;

evaluate 'Case 6: at READ COMMITTED, ALTER SERIAL, NEXT_VALUE and a rollback in one transaction; result = 1 before it, level 4, 8 in the transaction, then 9, increment_val 1';
create serial s28802_4 nocache;
select s28802_4.next_value from db_root;
commit;
set transaction isolation level read committed;
get transaction isolation level into :iso;
select :iso;
autocommit off;
alter serial s28802_4 increment by 7;
select s28802_4.next_value from db_root;
rollback;
autocommit on;
select s28802_4.next_value from db_root;
select increment_val from db_serial where name = 's28802_4';

evaluate 'Case 7: at REPEATABLE READ, ALTER SERIAL, NEXT_VALUE and a rollback in one transaction; result = level 5, 16 in the transaction, then 17, increment_val 1';
set transaction isolation level repeatable read;
get transaction isolation level into :iso;
select :iso;
autocommit off;
alter serial s28802_4 increment by 7;
select s28802_4.next_value from db_root;
rollback;
autocommit on;
select s28802_4.next_value from db_root;
select increment_val from db_serial where name = 's28802_4';

evaluate 'Case 8: at SERIALIZABLE, ALTER SERIAL, NEXT_VALUE and a rollback in one transaction; result = level 6, 24 in the transaction, then 25, increment_val 1';
set transaction isolation level serializable;
get transaction isolation level into :iso;
select :iso;
autocommit off;
alter serial s28802_4 increment by 7;
select s28802_4.next_value from db_root;
rollback;
autocommit on;
select s28802_4.next_value from db_root;
select increment_val from db_serial where name = 's28802_4';

set transaction isolation level read committed;

evaluate 'Case 9: an AUTO_INCREMENT column fills 1000 rows; result = 1000 1000 1 1000';
create table ai28802 (id int auto_increment, v int);
insert into ai28802 (v) select i from t28802 where i <= 1000;
select count(*), count(distinct id), min(id), max(id) from ai28802;
commit;

drop table ai28802;
drop serial s28802_1;
drop serial s28802_2a;
drop serial s28802_2b;
drop serial s28802_2c;
drop serial s28802_3a;
drop serial s28802_3b;
drop serial s28802_4;
drop table v28802;
drop table t28802;
commit;
