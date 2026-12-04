//CLEANUP1 JOB (OJS),'WORK FILE CLEANUP',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - GENERIC PIPELINE STAGE 5 OF 5 FOR THE CA-7        *
//* LEARNING PLATFORM CAPSTONE. STANDS FOR "CLEAN UP WORK FILES     *
//* AFTER THE PIPELINE FINISHES" - SEE                             *
//* doc/learning-platform/07-capstone.md.                          *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.CLEANUP1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
