/**
 *  This test case checks CREATE CLASS with BIT columns and the constraints UNIQUE, NOT NULL, SHARED, DEFAULT
 *  and PRIMARY KEY.
 *
 *  Since CBRD-28051 a table whose fixed-length part alone exceeds the maximum record size (16236 bytes, 16K page)
 *  is rejected at CREATE with ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE (-1434), because it could store no row.
 *  A BIT(1073741823) column keeps its full size in every row, so Case 1 is rejected, and Case 2 creates the
 *  same definition with a col1 that fits in one page.
 *
 *  Coverage:
 *    Case 1:  CREATE CLASS with a BIT(1073741823) column, whose fixed-length part exceeds the maximum record size, is rejected
 *    Case 2:  the same definition with a BIT(100000) col1 is created
 */

evaluate 'Case 1: CREATE CLASS with a BIT(1073741823) column is rejected; result = -1434';
CREATE CLASS ddl_0001(
   col1       bit(1073741823),
   col2       bit(1) DEFAULT B'1',
   col3       bit(1) NOT NULL,
   col4       bit(1) DEFAULT B'1' NOT NULL,
   col5       bit(1) dEfaUlt B'1' nOt nUlL,
   col6       bit(1) UNIQUE,
   col7       bit(1) UNIQUE NOT NULL,
   col8       bit(1) SHARED NULL,
   col9       bit(1) SHARED B'1' NOT NULL,
   col10      bit PRIMARY KEY
);

evaluate 'Case 2: the same definition with a BIT(100000) col1 is created';
-- unlike Case 1, col1 is bit(100000), 12500 bytes, which fits in one page
CREATE CLASS ddl_0001(
   col1       bit(100000),
   col2       bit(1) DEFAULT B'1',
   col3       bit(1) NOT NULL,
   col4       bit(1) DEFAULT B'1' NOT NULL,
   col5       bit(1) dEfaUlt B'1' nOt nUlL,
   col6       bit(1) UNIQUE,
   col7       bit(1) UNIQUE NOT NULL,
   col8       bit(1) SHARED NULL,
   col9       bit(1) SHARED B'1' NOT NULL,
   col10      bit PRIMARY KEY
);

drop ddl_0001;
