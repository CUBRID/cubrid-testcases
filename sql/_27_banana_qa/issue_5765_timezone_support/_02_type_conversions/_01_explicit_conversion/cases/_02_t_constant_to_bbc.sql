--cast TIME(L)TZ constant values to bit/lob data types


set timezone 'Asia/Seoul';

--test: cast ts constant values to bit/bfile/cfile types
select cast(time'12:00:01' as bit(20));
select cast(time'12:00:01' as bit varying);
select bfile_to_bit(cast(time'12:00:01' as bfile));
select cfile_to_char(cast(time'12:00:01' as cfile));

--test: cast ts constant values with time offset to bit/bfile/cfile types
select bfile_to_bit(cast(datetimeltz'2015-9-17 12:00:01 +8:00' as bfile));
select cfile_to_char(cast(datetimeltz'2015-9-17 12:00:01 +8:00' as cfile));

--test: cast ts constant values with geographic time zone to bit/bfile/cfile types
select cast(datetimetz'2015-9-17 12:00:01 America/New_York' as bit(20));
select cast(datetimetz'2015-9-17 12:00:01 America/New_York' as bit varying);
select bfile_to_bit(cast(datetimetz'2015-9-17 12:00:01 America/New_York' as bfile));
select cfile_to_char(cast(datetimetz'2015-9-17 12:00:01 America/New_York' as cfile));


set timezone 'Asia/Seoul';
