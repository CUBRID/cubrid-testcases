--cast DATETIME(L)TZ constant values to bit/lob data types


set timezone 'Asia/Seoul';

--test: cast ts constant values to bit/bfile/cfile types
select cast(datetime'2019-01-02 12:00:01.999' as bit(20));
select cast(datetime'2019-01-02 12:00:01.999' as bit varying);
select bfile_to_bit(cast(datetime'2019-01-02 12:00:01.999' as bfile));
select cfile_to_char(cast(datetime'2019-01-02 12:00:01.999' as cfile));

--test: cast ts constant values with time offset to bit/bfile/cfile types
select cast(datetimeltz'2019-01-02 12:00:01.999 +8:00' as bit(20));
select cast(datetimeltz'2019-01-02 12:00:01.999 +8:00' as bit varying);
select bfile_to_bit(cast(datetimeltz'2019-01-02 12:00:01.999 +8:00' as bfile));
select cfile_to_char(cast(datetimeltz'2019-01-02 12:00:01.999 +8:00' as cfile));

--test: cast ts constant values with geographic time zone to bit/bfile/cfile types
select cast(datetimetz'2019-01-02 12:00:01.999 America/New_York' as bit(20));
select cast(datetimetz'2019-01-02 12:00:01.999 America/New_York' as bit varying);
select bfile_to_bit(cast(datetimetz'2019-01-02 12:00:01.999 America/New_York' as bfile));
select cfile_to_char(cast(datetimetz'2019-01-02 12:00:01.999 America/New_York' as cfile));


set timezone 'Asia/Seoul';
