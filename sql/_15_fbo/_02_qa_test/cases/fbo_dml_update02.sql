
-- constraints, foreign key not on blob/clob column.
create class update2_album (id char(10) primary key, title varchar(100), artist cfile, bfile bfile);
create class update2_track (albumn char(10), dsk INTEGER, posn INTEGER, song cfile,fb bfile, foreign key (albumn) references update2_album(id));

insert into update2_album values ('001','aaaa', char_to_cfile('aaaa'), bit_to_bfile(B'101') );
insert into update2_album values ('002','bbbb', char_to_cfile('bbbb'), bit_to_bfile(B'101') );
insert into update2_album values ('003','cccc', char_to_cfile('cccc'), bit_to_bfile(B'101') );
insert into update2_album values ('004','dddd', char_to_cfile('dddd'), bit_to_bfile(B'101') );
insert into update2_album values ('005','eeee', char_to_cfile('eeee'), bit_to_bfile(B'101') );

insert into update2_track values ( '001' , 1,1,char_to_cfile('1212'), bit_to_bfile(X'1011') );
insert into update2_track values ( '001' , 2,2,char_to_cfile('2323'), bit_to_bfile(X'1011') );
insert into update2_track values ( '002' , 3,3,char_to_cfile('3434'), bit_to_bfile(X'1011') );
insert into update2_track values ( '002' , 4,4,char_to_cfile('4545'), bit_to_bfile(X'1011') );
insert into update2_track values ( '003' , 5,5,char_to_cfile('5656'), bit_to_bfile(X'1011') );
insert into update2_track values ( '003' , 6,6,char_to_cfile('6767'), bit_to_bfile(X'1011') );

update update2_album set id= '006' where id= '001';
update update2_album set id= '006' where id= '005';

select id,title,cfile_to_char(artist),bfile_to_bit(bfile) from update2_album order by id;
select albumn,dsk,posn,cfile_to_char(song),bfile_to_bit(fb) from update2_track order by 1,2;

delete from update2_track;
delete from update2_album;
drop class update2_track;
drop class update2_album;