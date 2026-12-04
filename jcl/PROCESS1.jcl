//PROCESS1 JOB (OJS),'PROCESS FEED FILE',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DATASET-TRIGGER DEMONSTRATION. FIRES ONLY ONCE     *
//* OJS.SAMPLE.FEEDFILE EXISTS (WAITFORDS= IN OPENJES.CONTROL) -    *
//* NO TIME= AT ALL, PURELY DATASET-DRIVEN. SEE                    *
//* doc/learning-platform/09-dataset-triggers.md.                  *
//*                                                                *
//* STEP2 DELETES THE FEED FILE AFTER "PROCESSING" IT - A REAL      *
//* DATASET-TRIGGERED JOB MUST CONSUME ITS TRIGGER (DELETE, RENAME, *
//* OR MOVE IT) OR IT WILL SEE THE SAME FILE STILL PRESENT AND       *
//* IMMEDIATELY RE-FIRE THE NEXT TIME THE SCHEDULER RESETS IT FOR A  *
//* NEW DAY (SEE OJSCHED'S DAILY ROLLOVER LOGIC).                    *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.PROCESS1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
//STEP2    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.FEEDFILE,DISP=(OLD,DELETE,DELETE)
