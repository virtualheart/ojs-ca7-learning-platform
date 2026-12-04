//EXTRACT1 JOB (OJS),'DATA EXTRACT',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - GENERIC PIPELINE STAGE 1 OF 5 FOR THE CA-7        *
//* LEARNING PLATFORM CAPSTONE. STANDS FOR "PULL RAW DATA" IN A    *
//* GENERIC EXTRACT/VALIDATE/LOAD/NOTIFY/CLEANUP PIPELINE - NOT    *
//* TIED TO ANY SPECIFIC PRODUCT. SEE                              *
//* doc/learning-platform/07-capstone.md.                          *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.EXTRACT1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
