--combination with group by ... having clause


create table variance_groupby(
	col1 int auto_increment primary key,
	col2 smallint,
	col3 char(30) default 'abc',
	col4 date default SYSDATE,
	col5 cfile,
	col6 monetary
);


insert into variance_groupby(col2, col3, col4, col5, col6) values(500, 'cubrid', '1990-10-10', 'aello@domainname.com', 123.12);
insert into variance_groupby(col2, col3, col4, col5, col6) values(500, 'cubrid', '1990-11-10', 'bello@domainname.com', 123.22);
insert into variance_groupby(col2, col3, col4, col5, col6) values(500, 'mysql', '1990-10-11', 'cello@domainname.com', 123.33);
insert into variance_groupby(col2, col3, col4, col5, col6) values(500, 'cubrid', '1990-10-10', 'dello@domainname.com', 123.44);
insert into variance_groupby(col2, col3, col4, col5, col6) values(500, 'cubrid', '1991-10-10', 'eello@domainname.com', 123.55);
insert into variance_groupby(col2, col3, col4, col5, col6) values(501, 'oracle', '1990-10-10', 'fello@domainname.com', 123.55);
insert into variance_groupby(col2, col3, col4, col5, col6) values(501, 'cubrid', '1992-10-10', 'gello@domainname.com', 123.66);
insert into variance_groupby(col2, col3, col4, col5, col6) values(501, 'oracle', '1990-11-10', 'hello@domainname.com', 123.77);
insert into variance_groupby(col2, col3, col4, col5, col6) values(501, 'mysql', '1990-10-10', 'iello@domainname.com', 123.88);
insert into variance_groupby(col2, col3, col4, col5, col6) values(501, 'cubrid', '1990-10-10', 'jello@domainname.com', 888.11);
insert into variance_groupby(col2, col3, col4, col5, col6) values(501, 'mysql', '1991-11-10', 'kello@domainname.com', 444.11);
insert into variance_groupby(col2, col3, col4, col5, col6) values(502, 'cubrid', '1990-10-10', 'lello@domainname.com', 555.33);
insert into variance_groupby(col2, col3, col4, col5, col6) values(502, 'mysql', '1990-10-10', 'mello@domainname.com', 888.55);
insert into variance_groupby(col2, col3, col4, col5, col6) values(502, 'mysql', '1992-10-10', 'nello@domainname.com', 292.14);
insert into variance_groupby(col2, col3, col4, col5, col6) values(503, 'mysql', '1992-10-10', 'oello@domainname.com', 928.45);
insert into variance_groupby(col2, col3, col4, col5, col6) values(503, 'cubrid', '1990-10-10', 'pello@domainname.com', 2902.123);
insert into variance_groupby(col2, col3, col4, col5, col6) values(503, 'cubrid', '1990-10-10', 'qello@domainname.com', 1231.54);
insert into variance_groupby(col2, col3, col4, col5, col6) values(503, 'oracle', '1993-11-10', 'rello@domainname.com', 888.234);
insert into variance_groupby(col2, col3, col4, col5, col6) values(503, 'oracle', '1993-10-10', 'sello@domainname.com', 123.555);
insert into variance_groupby(col2, col3, col4, col5, col6) values(503, 'cubrid', '1993-11-10', 'tello@domainname.com', 222.22);
insert into variance_groupby(col2, col3, col4, col5, col6) values(503, 'cubrid', '1992-10-10', 'uello@domainname.com', 222.22);
insert into variance_groupby(col2, col3, col4, col5, col6) values(504, 'mysql', '1994-10-10', 'vello@domainname.com', 11.1111);
insert into variance_groupby(col2, col3, col4, col5, col6) values(504, 'mysql', '1990-10-10', null, 322.111);
insert into variance_groupby(col2, col3, col4, col5, col6) values(504, 'cubrid', '1995-11-10', 'wello@domainname.com', 9999.99);
insert into variance_groupby(col2, col3, col4, col5, col6) values(505, 'cubrid', '1991-10-10', '', 123.33);
insert into variance_groupby(col2, col3, col4, col5, col6) values(505, 'cubrid', '1996-10-10', 'xello@domainname.com', 555.434);
insert into variance_groupby(col2, col3, col4, col5, col6) values(505, 'mysql', '1990-10-10', 'yello@domainname.com', 949.22);
insert into variance_groupby(col2, col3, col4, col5, col6) values(505, 'cubrid', '1995-10-10', null, 191.33);
insert into variance_groupby(col2, col3, col4, col5, col6) values(505, 'cubrid', '1990-10-10', 'zello@domainname.com', 5435.22);



--TEST: over() clause + group by
select col1, variance(col1) over() variance from variance_groupby group by col1;
select col2, variance(col2) over() variance from variance_groupby group by col2;
select col1, col2, variance(col2) over() variance from variance_groupby group by col1;
select col2, variance(unique col2) over() variance from variance_groupby group by col2;
select col1, col2, variance(distinctrow col1) over() variance from variance_groupby group by col1, col2;


--TEST: over(partition by) clause + group by
select col3, variance(all col6) over(partition by col3) variance from variance_groupby group by col3;
select col4, variance(col6) over(partition by col4) variance from variance_groupby group by col4;
select 1 from (select col3, col4, variance(unique col6) over(partition by col4) variance from variance_groupby group by col4);
select 1 from (select col3, col4, variance(distinct col6) over(partition by col3) variance from variance_groupby group by col3, col4);
select 1 from (select col3, col4, cfile_to_char(col5), variance(col6) over(partition by col4) variance from variance_groupby group by col3, col4);


--TEST: over(order by) clause + group by
select col1, variance(col1) over(order by col1) variance from variance_groupby group by col1;
select col2, variance(all col2) over(order by col2) variance from variance_groupby group by col2;
select col1, col2, variance(distinctrow col2) over(order by col1) variance from variance_groupby group by col1;
select 1 from (select col1, col2, variance(unique col6) over(order by col1, col2) variance, col3 from variance_groupby group by col2);
select col1, col2, variance(distinct col1) over(order by col2) variance from variance_groupby group by col1, col2;


--TEST: over(partition by.. order by ..) clause + group by
select col3, variance(col6) over(partition by col3 order by col3) variance from variance_groupby group by col3;
select col4, variance(all col2) over(partition by col4 order by col4) variance from variance_groupby group by col4;
select 1 from (select col3, col4, variance(unique col2) over(partition by col4 order by col3) variance from variance_groupby group by col4);
select 1 from (select col3, col4, variance(distinctrow col6) over(partition by col3 order by col4) variance from variance_groupby group by col3, col4);
select 1 from (select col3, col4, cfile_to_char(col5), variance(all col6) over(partition by col4 order by col3) variance from variance_groupby group by col3, col4);


--TEST: over(partition by.. order by ..) clause + group by ... having ...
select col1, variance(col1) over(partition by col1 order by col1) variance from variance_groupby group by col1 having col1 > 500;
select col4, variance(col2) over(partition by col4 order by col4) variance from variance_groupby group by col4 having right(max(cfile_to_char(col5)), 4) =  '.com';
select col1, col2, col3, col4, cfile_to_char(col5), variance(col6) over(partition by col3 order by col1) variance from variance_groupby group by col1, col2, col3, col4 having col2 in ('cubrid', 'mysql') and right(cfile_to_char(col5), 12) = '@domainname.com';




delete from variance_groupby;
drop table variance_groupby;


