--create table by list partition on bfile/cfile column and insert data

--bfile
create class insert7_t1 (a integer, b bfile)
        PARTITION BY LIST (a) (
            PARTITION p0 VALUES IN (1, 3, 5, 7, 9),
            PARTITION p1 VALUES IN (2, 4, 6, 8, 10),
            PARTITION p2 VALUES IN (11, 13, 15, 17, 19)
        );
        
insert into insert7_t1 (a, b) values(3, bit_to_bfile(X'0000'));
insert into insert7_t1 (a, b) values(6, bit_to_bfile(X'1000'));
insert into insert7_t1 (a, b) values(7, bit_to_bfile(X'0100'));
insert into insert7_t1 (a, b) values(13, bit_to_bfile(X'1001'));
insert into insert7_t1 (a, b) values(19, bit_to_bfile(X'0010'));
insert into insert7_t1 (a, b) values(8, bit_to_bfile(X'0111'));
insert into insert7_t1 (a, b) values(21, bit_to_bfile(X'0111'));

select a, bfile_to_bit(b) from insert7_t1__p__p0 order by a;
select a, bfile_to_bit(b) from insert7_t1__p__p1 order by a;
select a, bfile_to_bit(b) from insert7_t1__p__p2 order by a;

--insert a value which is not included in the partition value into bfile column
--error
insert into insert7_t1 (a, b) values(101, bit_to_bfile(X'1111'));

delete from insert7_t1;
drop table insert7_t1;


--cfile
create class insert7_t2 (a integer auto_increment, b cfile, c char(10))
        PARTITION BY LIST (c) (
            PARTITION p0 VALUES IN ('aaa', 'bbb', 'ccc', 'ddd'),
            PARTITION p1 VALUES IN ('eee', 'fff', 'ggg', 'hhh'),
            PARTITION p2 VALUES IN ('iii', 'jjj', 'kkk', 'lll')
        );
        
insert into insert7_t2 (b, c) values(char_to_cfile('aaa1'), 'bbb');
insert into insert7_t2 (b, c) values(char_to_cfile('bbb1'), 'kkk');
insert into insert7_t2 (b, c) values(char_to_cfile('ccc2'), 'ggg');
insert into insert7_t2 (b, c) values(char_to_cfile('ddd2'), 'ddd');
insert into insert7_t2 (b, c) values(char_to_cfile('bbb3'), 'hhh');
insert into insert7_t2 (b, c) values(char_to_cfile('ccc3'), 'eee');
insert into insert7_t2 (b, c) values(char_to_cfile('zzz3'), 'zzz');

select a, cfile_to_char(b), c from insert7_t2__p__p0 order by a;
select a, cfile_to_char(b), c from insert7_t2__p__p1 order by a;
select a, cfile_to_char(b), c from insert7_t2__p__p2 order by a;

--insert a value which is not included in the partition value into bfile column
--error
insert into insert7_t2 (b, c) values(char_to_cfile('fff6'), 'abcd');

delete from insert7_t2;
drop table insert7_t2;
