--TEST: insert into a bfile column with bin() function


create table b1(a bfile, b int);

--TEST: insert data into bfile column with bin() function
insert into b1 values(bit_to_bfile(bin(100)), 1);
insert into b1 values(bit_to_bfile(bin(23456)), 2), (bit_to_bfile(bin(989342)), 3);

--TEST: check insert result
select bfile_to_bit(a), b from b1 order by 1;

delete from b1;
drop table b1;



create table b2(a bfile, b char(10));

--TEST: insert data into bit(n) column with bin() function
insert into b2 values(bit_to_bfile(bin(-7384298749283)), 'aaa');
insert into b2 values(bit_to_bfile(bin(-489392043234)), 'bbb'), (bit_to_bfile(bin(989342.564345)), 'ccc');

--TEST: check insert result
select b, bfile_to_bit(a) from b2 order by 1;

delete from b2;
drop table b2;
