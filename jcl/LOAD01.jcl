//LOAD01   JOB (OJS),'DATA LOAD',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - GENERIC PIPELINE STAGE 3 OF 5 FOR THE CA-7        *
//* LEARNING PLATFORM CAPSTONE. STANDS FOR "LOAD VALIDATED DATA     *
//* INTO ITS TARGET" - SEE doc/learning-platform/07-capstone.md.   *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.LOAD01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
