--update columns with default value of UNIX_TIMESTAMP()
--each DEFAULT reads the clock by itself, so check that a new value is between the clock before the updates (@t0) and the clock now



create table u02(id int primary key, col1 timestamp default UNIX_TIMESTAMP() unique, col2 timestamp default UNIX_TIMESTAMP() not null, col3 timestamp default UNIX_TIMESTAMP(), col4 timestamp default UNIX_TIMESTAMP());

insert into u02 values(1, timestamp'12/12/2000 12:12:12', '12/12/2000 12:12:12', '12/12/2000 12:12:12', '12/12/2000 12:12:12');
insert into u02 values(2, timestamp'11/11/2000 11:11:11', '11/11/2000 11:11:11', '11/11/2000 11:11:11', '11/11/2000 11:11:11');
insert into u02 values(3, timestamp'10/10/2000 10:10:10', '10/10/2000 10:10:10', '10/10/2000 10:10:10', '10/10/2000 10:10:10');
insert into u02 values(4, timestamp'09/09/2000 09:09:09', '09/09/2000 09:09:09', '09/09/2000 09:09:09', '09/09/2000 09:09:09');
insert into u02 values(5, timestamp'08/08/2000 08:08:08', '08/08/2000 08:08:08', '08/08/2000 08:08:08', '08/08/2000 08:08:08');


set @t0 = unix_timestamp();

--TEST: error, unique constraint violance
update u02 set col1=default;

update u02 set col2=default;
select if (unix_timestamp(col2) between @t0 and unix_timestamp(), 'ok', 'nok') from u02;

--TEST: where clause
update u02 set col1=default where id=1;
select if (unix_timestamp(col1) between @t0 and unix_timestamp(), 'ok', 'nok') from u02 where id=1;
--col2 already has the current time: put an old value back, so that the next two updates of col2 have to change it
update u02 set col2='12/12/2000 12:12:12';
update u02 set col3=default, col4=default, col2=default where id=1;
select if (unix_timestamp(col3) between @t0 and unix_timestamp(), 'ok', 'nok') from u02 where id=1;
select if (unix_timestamp(col4) between @t0 and unix_timestamp(), 'ok', 'nok') from u02 where id=1;
select if (unix_timestamp(col2) between @t0 and unix_timestamp(), 'ok', 'nok') from u02 where id=1;


--TEST: order by clause
update u02 set col2=default where id > 1 order by id desc;
select if (unix_timestamp(col2) between @t0 and unix_timestamp(), 'ok', 'nok') from u02 where id>1;


--TEST: order by and limit
--default(col5) * -1: the clock never gives a negative value, so the sign shows that the expression was evaluated
alter table u02 add column col5 int default UNIX_TIMESTAMP();
update u02 set col3=default, col4=default, col5=default(col5) * -1 where id < 4 order by id desc limit 1;
select if (unix_timestamp(col3) between @t0 and unix_timestamp(), 'ok', 'nok') from u02 where id=3;
select if (col5 * -1 between @t0 and unix_timestamp(), 'ok', 'nok') from u02 where id=3;
select if (col3='11/11/2000 11:11:11', 'ok', 'nok') from u02 where id=2;
update u02 set col3=default order by id desc limit 2;
select if (unix_timestamp(col3) between @t0 and unix_timestamp(), 'ok', 'nok') from u02 where id>3;

select if (count(*) = 5, 'ok', 'nok') from u02;


drop table u02;
drop variable @t0;




