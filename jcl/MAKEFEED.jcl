//MAKEFEED JOB (OJS),'SIMULATE FEED ARRIVAL',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* UTILITY JOB - NOT PART OF THE SCHEDULER ITSELF. SUBMIT THIS TO *
//* SIMULATE "THE FEED FILE ARRIVED" - CREATES OJS.SAMPLE.FEEDFILE, *
//* WHICH PROCESS1's WAITFORDS= IS WATCHING FOR. SEE                *
//* doc/learning-platform/09-dataset-triggers.md.                   *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.FEEDFILE,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
