/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Verify SERVER option numeric values (PORT)
 *
 *  Coverage:
 *    Case 1:  PORT above 65535 fails in the parser (error)
 *    Case 2:  PORT 65535 is accepted and stored
 *    Case 3:  ALTER PORT 65534 is accepted and stored; ALTER PORT above 65535 fails in the parser (error)
 */

DROP SERVER IF EXISTS srv1;

-- ===========================================================================
-- PORT range check
-- ===========================================================================
evaluate 'Case 1: PORT above 65535 fails in the parser (error)';
-- PORT is an unsigned integer up to 65535 in the grammar, not a NUMERIC with the range of 10^38
CREATE SERVER srv1 (
  HOST='localhost',
  PORT=65536,
  DBNAME=demodb,
  USER=dba
);
CREATE SERVER srv1 (
  HOST='localhost',
  PORT=100000000000000000000000000000000000000,
  DBNAME=demodb,
  USER=dba
);

evaluate 'Case 2: PORT 65535 is accepted and stored';
CREATE SERVER srv1 (
  HOST='localhost',
  PORT=65535,
  DBNAME=demodb,
  USER=dba
);
SELECT link_name, port FROM db_server WHERE link_name = 'srv1';

evaluate 'Case 3: ALTER PORT 65534 is accepted and stored; ALTER PORT above 65535 fails in the parser (error)';
ALTER SERVER srv1 CHANGE PORT=65534;
SELECT link_name, port FROM db_server WHERE link_name = 'srv1';
ALTER SERVER srv1 CHANGE PORT=65536;
ALTER SERVER srv1 CHANGE PORT=100000000000000000000000000000000000000;

DROP SERVER IF EXISTS srv1;
