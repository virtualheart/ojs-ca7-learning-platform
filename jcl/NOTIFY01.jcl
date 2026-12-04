//NOTIFY01 JOB (OJS),'COMPLETION NOTIFY',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - GENERIC PIPELINE STAGE 4 OF 5 FOR THE CA-7        *
//* LEARNING PLATFORM CAPSTONE. STANDS FOR "TELL SOMEONE THE LOAD   *
//* FINISHED" - SEE doc/learning-platform/07-capstone.md.          *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.NOTIFY01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
