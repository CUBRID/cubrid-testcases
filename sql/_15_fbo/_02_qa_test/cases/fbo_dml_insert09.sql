--create table by hash partition on bfile/cfile column and insert data

--bfile
create class insert9_t1 (a integer auto_increment, b bfile)
        PARTITION BY HASH (b)
        partitions 4;

--cfile
create class insert9_t1 (a integer auto_increment, b cfile)
        PARTITION BY RANGE(b)
        PARTITIONS 4;



--create table by hash partition on non-bfile/cfile column and insert data

create class insert9_t1 (a integer auto_increment, b bfile)
        PARTITION BY HASH (a)
        partitions 4;
        
insert into insert9_t1 (b) values(bit_to_bfile(X'0001'));
insert into insert9_t1 (b) values(bit_to_bfile(X'0000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'10000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'10000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'010000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'010000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'1001000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'1001000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'00100000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'00100000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'010000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'1001000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'1001000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'00100000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'00100000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'010000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'1001000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'1001000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'00100000'));
insert into insert9_t1 (b) values(bit_to_bfile(X'00100111111111'));

select a, bfile_to_bit(b) from insert9_t1__p__p0 order by a;
select a, bfile_to_bit(b) from insert9_t1__p__p1 order by a;
select a, bfile_to_bit(b) from insert9_t1__p__p2 order by a;
select a, bfile_to_bit(b) from insert9_t1__p__p3 order by a;

delete from insert9_t1;
drop table insert9_t1;



create class insert9_t1 (a integer auto_increment, b bfile, c cfile, d varchar)
        PARTITION BY HASH(d)
        PARTITIONS 4;
        
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('c'), 'aaa');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('cd'), 'bbb');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('cdef'), 'ccc');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('abcde'), 'ddd');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('eeeee'), 'eee');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('a12bcd66'), 'fff');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('hahahahahha'), 'ggg');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('zzzzz'), 'hhh');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('uuuuuuu'), 'iii');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('67t'), 'jjj');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('SDFASDFA'), 'kkk');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('fkdfewasdfga'), 'lll');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('78asdjlaksjfaklsdfasdfafsd'), 'mmm');
insert into insert9_t1 (b, c, d) values(bit_to_bfile(X'10101'), char_to_cfile('74ijajkl;ddfhdj'), 'n''nn');

select a, bfile_to_bit(b), cfile_to_char(c), d from insert9_t1__p__p0 order by 1;
select a, bfile_to_bit(b), cfile_to_char(c), d from insert9_t1__p__p1 order by 1;
select a, bfile_to_bit(b), cfile_to_char(c), d from insert9_t1__p__p2 order by 1;
select a, bfile_to_bit(b), cfile_to_char(c), d from insert9_t1__p__p3 order by 1;

delete from insert9_t1;
drop table insert9_t1;
