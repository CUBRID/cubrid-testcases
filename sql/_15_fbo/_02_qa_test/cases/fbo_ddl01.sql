-- error
-- constraints, primary key on bfile/cfile column.
create class pk1 (a int, b bfile primary key, c string); 
create class pk2 (a int, b cfile primary key, c string); 
drop pk1;
drop pk2;

-- ok
-- constraints, primary key not on bfile/cfile column.
create class pk3 (a int primary key, b bfile , c string); 
create class pk4 (a int primary key, b cfile, c string); 
insert into pk3 values (1,bit_to_bfile(X'aaabbb'),'abc');
insert into pk4 values (1,char_to_cfile('aaabbb'),'abc');
select a,bfile_to_bit(b),c from pk3 order by 1,2,3;
select a,cfile_to_char(b),c from pk4 order by 1,2,3;
delete from  pk3;
delete from  pk4;
drop pk3;
drop pk4;



-- error
-- constraints, foreign key on bfile/cfile column.
create class fp1 (id bfile primary key, title varchar(100), artist varchar(100));
create class ff1 (albumn bfile, song varchar(255), foreign key (albumn) references fp1(id));
drop fp1;
drop ff1;

create class fp2 (id cfile primary key, title varchar(100), artist varchar(100));
create class ff2 (albumn cfile, song varchar(255), foreign key (albumn) references fp2(id));
drop fp2;
drop ff2;

-- ok
-- constraints, foreign key not on bfile/cfile column.
create class fp3 (id char(10) primary key, title varchar(100), artist bfile);
create class ff3 (albumn char(10), dsk cfile, song varchar(255), foreign key (albumn) references fp3(id));
insert into fp3 values ('1','title',bit_to_bfile(X'111aaa'));
insert into ff3 values ('1',char_to_cfile('dddeeesss'),'song');
select id,title,bfile_to_bit(artist),albumn, cfile_to_char(dsk), song from fp3,ff3 where fp3.id=ff3.albumn;
delete from ff3;
delete from fp3;
drop ff3;
drop fp3;

create class fp4 (id char(10) primary key, title varchar(100), artist cfile);
create class ff4 (albumn char(10), dsk cfile, song varchar(255), foreign key (albumn) references fp4(id));
insert into fp4 values ('1','title',char_to_cfile('ccccaaaa'));
insert into ff4 values ('2',char_to_cfile('xxxxxx'),'sssooonnnggg');
insert into ff4 values ('1',char_to_cfile('xxxxxx'),'sssooonnnggg');
select id,title,bfile_to_bit(artist),albumn, cfile_to_char(dsk), song from fp4,ff4 where fp4.id=ff4.albumn;
delete from fp4;
delete from ff4;
delete from fp4;
drop ff4;
drop fp4;



-- error
-- constraints, shared on bfile/cfile column.
create class sh1 (name varchar(10), photo bfile shared bit_to_bfile(X'1020abc'));
create class sh2 (name varchar(10), photo cfile shared char_to_cfile('aaaaaaaaabbb'));
drop sh1;
drop sh2;

-- ok
-- constraints, shared not on bfile/cfile column.
create class sh3 (name varchar(10), photo bfile,gender char(1) shared 'M');
create class sh4 (name varchar(10), photo cfile,gender char(1) shared 'M');
insert into sh3(name,photo) values ('Joe',bit_to_bfile(X'111aaaccc'));
insert into sh3 values ('Joe',bit_to_bfile(X'111aaaccc'),'W');
insert into sh4(name,photo) values ('Joe',char_to_cfile('zzz111aaaccc'));
insert into sh4 values ('Joe',char_to_cfile('zzz111aaaccc'),'W');
select name, bfile_to_bit(photo),gender from sh3 order by 1,2,3;
select name, cfile_to_char(photo),gender from sh4 order by 1,2,3;
delete from sh3;
delete from sh4;
drop sh3;
drop sh4;



-- error
-- constraints, default on bfile/cfile column.
create class df1 (name varchar(10), photo bfile default bit_to_bfile(X'1020abc'));
create class df2 (name varchar(10), photo cfile default char_to_cfile('aaaaaaaaabbb'));
drop df1;
drop df2;

-- ok
-- constraints, default not on bfile/cfile column.
create class df3 (name varchar(10), photo bfile,gender char(1) default 'M');
create class df4 (name varchar(10), photo cfile,gender char(1) default 'M');
insert into df3 values ('Lucy',bit_to_bfile(X'aaabbbccc'),'W');
insert into df3(name,photo) values ('Lily',bit_to_bfile(X'1aaabbbccc'));
insert into df4 values ('Lucy',char_to_cfile('aaabbbccc'),'W');
insert into df4(name,photo) values ('Lily',char_to_cfile('1aaabbbccc'));
select name,bfile_to_bit(photo),gender from df3 order by 1 desc;
select name,cfile_to_char(photo),gender from df4 order by 1 desc;
delete from df3;
delete from df4;
drop df3;
drop df4;



-- error
-- constraints, 'not null' on bfile/cfile column.
create class nn1 (name varchar(10), photo bfile not null);
create class nn2 (name varchar(10), photo cfile not null);
drop nn1;
drop nn2;

-- ok
-- constraints, 'not null' not on bfile/cfile column.
create class nn3 (name varchar(10), photo bfile, gender char(1) not null);
create class nn4 (name varchar(10), photo cfile, gender char(1) not null);
insert into nn3 values ('nn', bit_to_bfile(X'aabbcc'),'M');
insert into nn3(name,photo,gender) values ('nn',bit_to_bfile(X'aaccbb'),null);
insert into nn3(name,photo) values ('nn',bit_to_bfile(X'aaccbb'));
insert into nn4 values ('nn', char_to_cfile('aabbcc'),'M');
insert into nn4(name,photo,gender) values ('nn',char_to_cfile('aaccbb'),null);
insert into nn4(name,photo) values ('nn',char_to_cfile('aaccbb'));
select name, bfile_to_bit(photo),gender from nn3 order by 1,2,3;
select name, cfile_to_char(photo),gender from nn4 order by 1,2,3;
delete from nn3;
delete from nn4;
drop nn3;
drop nn4;



-- error 
-- constraints, unique on bfile/cfile column.
create class un1 (name varchar(10), photo bfile, gender char(1), unique(name,photo));
create class un2 (name varchar(10), photo cfile, gender char(1), unique(name,photo));
drop un1;
drop un2;

-- ok
-- constraints, unique not on bfile/cfile column.
create class un3 (name varchar(10), photo bfile, gender char(1), unique(name,gender));
create class un4 (name varchar(10), photo cfile, gender char(1), unique(name,gender));
insert into un3 values ('un3',bit_to_bfile(X'bbbddd'),'M');
insert into un3 values ('un3',bit_to_bfile(X'bbbddd'),'M');
insert into un4 values ('un4',char_to_cfile('bbbddd'),'M');
insert into un4 values ('un4',char_to_cfile('bbbddd'),'M');
select name, bfile_to_bit(photo),gender from un3 order by 1,2,3;
select name, cfile_to_char(photo),gender from un4 order by 1,2,3;
delete from un3;
delete from un4;
drop un3;
drop un4;


-- error
-- constraints, auto_increment on bfile/cfile column.
create class ai1 (id int, name varchar(10), photo bfile auto_increment, gender char(1));
create class ai2 (id int, name varchar(10), photo cfile auto_increment, gender char(1));
drop ai1;
drop ai2;

-- ok
-- constraints, auto_increment not on bfile/cfile column.
create class ai3 (id int auto_increment, name varchar(10), photo bfile, gender char(1));
create class ai4 (id int auto_increment, name varchar(10), photo cfile, gender char(1));
insert into ai3 values (null,'name',bit_to_bfile(X'bbbccc'),'M');
insert into ai3 values (null,'name',bit_to_bfile(X'bbbccc'),'M');
insert into ai3 values (null,'name',bit_to_bfile(X'bbbccc'),'M');
insert into ai4 values (null,'name',char_to_cfile('bbbccc'),'M');
insert into ai4 values (null,'name',char_to_cfile('bbbccc'),'M');
insert into ai4 values (null,'name',char_to_cfile('bbbccc'),'M');
select id,name,bfile_to_bit(photo),gender from ai3 order by 1,2,3;
select id,name,cfile_to_char(photo),gender from ai4 order by 1,2,3;
delete from ai3;
delete from ai4;
drop ai3;
drop ai4;


  
