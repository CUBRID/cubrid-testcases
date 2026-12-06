--create table by range partition on bfile/cfile column and insert data

--bfile
--error
create class insert8_t1 (a integer auto_increment, b bfile)
        PARTITION BY RANGE(data_length(b)) (
            PARTITION p0 VALUES LESS THAN (10),
            PARTITION p1 VALUES LESS THAN (12),
            PARTITION p2 VALUES LESS THAN (15)
        );

--cfile
--error
create class insert8_t1 (a integer auto_increment, b cfile)
        PARTITION BY RANGE(b) (
            PARTITION p0 VALUES LESS THAN (3),
            PARTITION p0 VALUES LESS THAN (6),
            PARTITION p0 VALUES LESS THAN (9)
        );


--create table by range partition on non-bfile/cfile column and insert data

create class insert8_t1 (a integer auto_increment, b bfile, c smallint)
        PARTITION BY RANGE(c) (
            PARTITION p0 VALUES LESS THAN (100),
            PARTITION p1 VALUES LESS THAN (1000),
            PARTITION p2 VALUES LESS THAN (10000)
        );
        
insert into insert8_t1 (b, c) values(bit_to_bfile(X'0001'), 999);
insert into insert8_t1 (b, c) values(bit_to_bfile(X'0000'), 34);
insert into insert8_t1 (b, c) values(bit_to_bfile(X'10000'), 8463);
insert into insert8_t1 (b, c) values(bit_to_bfile(X'10000'), 1);
insert into insert8_t1 (b, c) values(bit_to_bfile(X'010000'), 884);
insert into insert8_t1 (b, c) values(bit_to_bfile(X'010000'), 8099);
insert into insert8_t1 (b, c) values(bit_to_bfile(X'1001000'), 22);
insert into insert8_t1 (b, c) values(bit_to_bfile(X'1001000'), 101);
insert into insert8_t1 (b, c) values(bit_to_bfile(X'00100000'), 9999);
insert into insert8_t1 (b, c) values(bit_to_bfile(X'00100000'), 2325);

select a, bfile_to_bit(b), c from insert8_t1__p__p0 order by 1;
select a, bfile_to_bit(b), c from insert8_t1__p__p1 order by 1;
select a, bfile_to_bit(b), c from insert8_t1__p__p2 order by 1;

--insert a value which is out of the range of the partition value
--error??
insert into insert8_t1 (b, c) values(bit_to_bfile(X'11111111111111'), 28393);

delete from insert8_t1;
drop table insert8_t1;



create class insert8_t1 (a integer auto_increment, b cfile, c string)
        PARTITION BY RANGE(char_length(c)) (
            PARTITION p0 VALUES LESS THAN (5),
            PARTITION p1 VALUES LESS THAN (8),
            PARTITION p2 VALUES LESS THAN (12)
        );
        
insert into insert8_t1 (b, c) values(char_to_cfile('c'), 'aaa');
insert into insert8_t1 (b, c) values(char_to_cfile('cd'), 'aaaa');
insert into insert8_t1 (b, c) values(char_to_cfile('cdef'), 'aaaaa');
insert into insert8_t1 (b, c) values(char_to_cfile('abcde'), 'aaaaaa');
insert into insert8_t1 (b, c) values(char_to_cfile('eeeee'), 'aaaaaaa');
insert into insert8_t1 (b, c) values(char_to_cfile('a12bcd66'), 'aaaaaaaa');
insert into insert8_t1 (b, c) values(char_to_cfile('hahahahahha'), 'aaaaaaaaa');
insert into insert8_t1 (b, c) values(char_to_cfile('zzzzz'), 'aaaaaaaaaa');
insert into insert8_t1 (b, c) values(char_to_cfile('uuuuuuu'), 'aaaaaaaaaaa');

select a, cfile_to_char(b), c from insert8_t1__p__p0 order by 1;
select a, cfile_to_char(b), c from insert8_t1__p__p1 order by 1;
select a, cfile_to_char(b), c from insert8_t1__p__p2 order by 1;

--insert a value which is out of the range of the partition value
--error??
insert into insert8_t1 (b, c) values(char_to_cfile('oooooooooooooooooooooooo'), 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa');

delete from insert8_t1;
drop table insert8_t1;
