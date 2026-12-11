--cast TIMESTAMP(L)TZ constant values to bit/lob data types


set timezone 'Asia/Seoul';

--test: cast ts constant values to bit/bfile/cfile types
select cast(timestamp'2019-01-02 12:00:01' as bit(20));
select cast(timestamp'2019-01-02 12:00:01' as bit varying);
select bfile_to_bit(cast(timestamp'2019-01-02 12:00:01' as bfile));
select cfile_to_char(cast(timestamp'2019-01-02 12:00:01' as cfile));

--test: cast ts constant values with time offset to bit/bfile/cfile types
select cast(timestampltz'2019-01-02 12:00:01 +8:00' as bit(20));
select cast(timestampltz'2019-01-02 12:00:01 +8:00' as bit varying);
select bfile_to_bit(cast(timestampltz'2019-01-02 12:00:01 +8:00' as bfile));
select cfile_to_char(cast(timestampltz'2019-01-02 12:00:01 +8:00' as cfile));

--test: cast ts constant values with geographic time zone to bit/bfile/cfile types
select cast(timestamptz'2019-01-02 12:00:01 America/New_York' as bit(20));
select cast(timestamptz'2019-01-02 12:00:01 America/New_York' as bit varying);
select bfile_to_bit(cast(timestamptz'2019-01-02 12:00:01 America/New_York' as bfile));
select cfile_to_char(cast(timestamptz'2019-01-02 12:00:01 America/New_York' as cfile));


set timezone 'Asia/Seoul';
