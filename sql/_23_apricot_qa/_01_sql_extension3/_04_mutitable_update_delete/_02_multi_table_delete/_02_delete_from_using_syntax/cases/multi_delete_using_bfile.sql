--TEST: delete from 2 tables with bfile type column for join condition

--+ holdcas on;
set system parameters 'dont_reuse_heap_file=yes';

create table md_bfile1(id1 smallint primary key, col1 char(20), col2 bfile);
insert into md_bfile1 values(1, 'aaa', bit_to_bfile(B'1010')), (2, 'bbb', bit_to_bfile(B'1101')), (3, 'ccc', bit_to_bfile(B'1011')), (4, 'ddd', bit_to_bfile(B'1110')), (5, 'eee', bit_to_bfile(B'10010')), (6, 'fff', bit_to_bfile(B'10101'));
insert into md_bfile1 values(7, 'ggg', bit_to_bfile(B'101')), (8, 'hhh', bit_to_bfile(B'110')), (9, 'iii', bit_to_bfile(B'111')), (10, 'jjj', bit_to_bfile(B'10111')), (11, 'kkk', bit_to_bfile(B'11001')), (12, 'lll', bit_to_bfile(B'10001'));


create table md_bfile2(id2 smallint, col1 bigint, col2 bfile, col3 bit(8));
insert into md_bfile2 values(2, 5, bit_to_bfile(B'1'), B'1'), (4, 10, bit_to_bfile(B'11'), B'110'), (6, 13, bit_to_bfile(B'1101'), B'111'), (8, 22, bit_to_bfile(B'10111'), B'1011'), (10, 45, bit_to_bfile(B'10001'), B'10001'), (12, 57, bit_to_bfile(B'10101'), B'10101');


select id1, col1, bfile_to_bit(col2) from md_bfile1 order by 1;
select id2, col1, bfile_to_bit(col2), col3 from md_bfile2 order by 1;


--TEST: without table aliases, non-equijoin, 1 row deleted
delete from md_bfile1 using md_bfile1, md_bfile2 where bfile_to_bit(md_bfile1.col2) = col3 and md_bfile1.col1='lll';
select id1, col1, bfile_to_bit(col2) from md_bfile1 order by 1;
select if (count(*) = 6, 'ok', 'nok') from md_bfile2;


--!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!CUBRID BUG:CUBRIDSUS-8863!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
--TEST: delete and select from the same table
--delete from md_bfile1, md_bfile2 using md_bfile1, md_bfile2 where bfile_to_bit(md_bfile1.col2) > (select min(bfile_to_bit(col2)) from md_bfile2) and md_bfile1.col1='lll';
--select if (count(*) = 11, 'ok', 'nok') from md_bfile1;
--select if (count(*) = 6, 'ok', 'nok') from md_bfile2;


--TEST: with table aliases, derived table, 1 row deleted
delete from m2 using (select id1, col2 from md_bfile1) as m1, md_bfile2 m2 where bfile_to_bit(m1.col2)=bfile_to_bit(m2.col2) and m1.id1=(select max(id1) from md_bfile1);
select if (count(*) = 11, 'ok', 'nok') from md_bfile1;
select if (count(*) = 6, 'ok', 'nok') from md_bfile2;


--TEST: inner join, no matched results
delete from m1 using md_bfile1 as m1 inner join md_bfile2 as m2 on bfile_to_bit(m1.col2)=m2.col3 where m2.col1 > (select 100);
select if (count(*) = 11, 'ok', 'nok') from md_bfile1;
select if (count(*) = 6, 'ok', 'nok') from md_bfile2;


--TEST: left outer join, one table with an alias and the other without
--TEST: delete and select from the same table
delete from m1 using md_bfile1 m1 left outer join md_bfile2 on bfile_to_bit(m1.col2)=bfile_to_bit(md_bfile2.col2) where m1.id1 < (select count(concat(m1.col1, m2.col1)) from md_bfile1 m1 inner join md_bfile2 m2 on m1.id1=m2.id2);
select if (count(*) = 7, 'ok', 'nok') from md_bfile1;
select if (count(*) = 6, 'ok', 'nok') from md_bfile2;


--TEST: right outer join
--TEST: success, 4 rows deleted
delete from m1, m2 using md_bfile1 m1 right outer join md_bfile2 m2 on bfile_to_bit(m1.col2)=m2.col3 where m1.id1 > (select count(concat(col1, 'a')) from md_bfile2 m2 where id2 < 9);
select if (count(*) = 4, 'ok', 'nok') from md_bfile1;
select if (count(*) = 3, 'ok', 'nok') from md_bfile2;


--TEST: delete all data
delete from m1, m2 using md_bfile1 m1, md_bfile2 m2;


drop table md_bfile1, md_bfile2;
set system parameters 'dont_reuse_heap_file=no';
--+ holdcas off;





