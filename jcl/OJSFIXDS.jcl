//OJSFIX   JOB (OJS),'OJS FIX STATE DS',CLASS=A,MSGCLASS=A,
//             NOTIFY=&SYSUID
//*--------------------------------------------------------------*
//* OPENJES SCHEDULER - REBUILD OPENJES.STATE/LOG/HISTORY          *
//*                                                                *
//* PROBLEM: THE ORIGINAL IEFBR14 ALLOCATION IN OJSINST LEFT THE   *
//*          DSORG UNKNOWN (LISTDS SHOWS **), SO QSAM REFUSES TO   *
//*          OPEN THEM:  IEC020I 001-3, OPENJES.STATE             *
//*                                                                *
//* FIX    : REALLOCATE WITH DSORG=PS EXPLICITLY.  LOG/HISTORY ARE *
//*          ALSO SEEDED WITH ONE BLANK RECORD AS A BELT-AND-      *
//*          BRACES TEST (STATE IS LEFT EMPTY ON PURPOSE, SO WE    *
//*          CAN SEE WHETHER DSORG=PS ALONE IS ENOUGH).            *
//*                                                                *
//* SAFE TO RERUN: FIRST STEP DELETES THE THREE TARGETS.           *
//* STATE IS ONLY A CACHE - OJSCHED RECREATES IT ON THE NEXT RUN.  *
//*--------------------------------------------------------------*
//DELDS    EXEC PGM=IEFBR14
//D1       DD DSN=OPENJES.STATE,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D2       DD DSN=OPENJES.LOG,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D3       DD DSN=OPENJES.HISTORY,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//*--------------------------------------------------------------*
//* STATE: ALLOCATE ONLY (NO RECORDS) - DSORG=PS, EMPTY            *
//*--------------------------------------------------------------*
//MAKEST   EXEC PGM=IEFBR14
//STATE    DD DSN=OPENJES.STATE,DISP=(NEW,CATLG),UNIT=SYSDA,
//            SPACE=(TRK,(5,5)),
//            DCB=(DSORG=PS,RECFM=FB,LRECL=80,BLKSIZE=8000)
//*--------------------------------------------------------------*
//* LOG: ALLOCATE + SEED ONE BLANK RECORD (80 SPACES)              *
//*--------------------------------------------------------------*
//MAKELG   EXEC PGM=IEBGENER
//SYSPRINT DD SYSOUT=*
//SYSIN    DD DUMMY
//SYSUT1   DD *
                                                                                
/*
//SYSUT2   DD DSN=OPENJES.LOG,DISP=(NEW,CATLG),UNIT=SYSDA,
//            SPACE=(TRK,(10,10)),
//            DCB=(DSORG=PS,RECFM=FB,LRECL=80,BLKSIZE=8000)
//*--------------------------------------------------------------*
//* HISTORY: ALLOCATE + SEED ONE BLANK RECORD (80 SPACES)          *
//*--------------------------------------------------------------*
//MAKEHS   EXEC PGM=IEBGENER
//SYSPRINT DD SYSOUT=*
//SYSIN    DD DUMMY
//SYSUT1   DD *
                                                                                
/*
//SYSUT2   DD DSN=OPENJES.HISTORY,DISP=(NEW,CATLG),UNIT=SYSDA,
//            SPACE=(TRK,(10,10)),
//            DCB=(DSORG=PS,RECFM=FB,LRECL=80,BLKSIZE=8000)
//*
