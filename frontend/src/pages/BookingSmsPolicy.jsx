import React from "react";
import { Link } from "react-router-dom";
import { SMS_BRAND, SMS_PRIVACY, SMS_SUPPORT, SMS_TERMS } from "../components/bookingSmsCopy";

export default function BookingSmsPolicy({ privacy = false }) {
  const title = privacy ? "SMS Privacy Policy" : "SMS Terms";
  return (
    <main className="mx-auto max-w-2xl space-y-6 px-5 py-12 text-gray-900">
      <p className="font-medium">{SMS_BRAND}</p>
      <h1 className="text-3xl font-semibold">{title}</h1>
      {privacy ? (
        <>
          <p>When you check the optional text box, book and your number is eligible, we keep the appointment, phone number, consent time, and version of the wording. We use this information to manage your permission and, when texting is available, send confirmations and reminders for that appointment.</p>
          <p>We do not sell or share your mobile information or text consent with third parties for marketing or promotional purposes. We may share the information needed to deliver these appointment texts and manage opt-outs with our messaging provider and carriers.</p>
        </>
      ) : (
        <>
          <p>{SMS_BRAND} offers optional appointment confirmation and reminder texts when the texting pilot is available. Choose the separate, unchecked box when you make a new booking. Your booking and usual email still work if you leave it unchecked.</p>
          <p>Texts are sent only after we confirm your appointment time. Get up to two texts per appointment. Message frequency may vary. Standard message and data rates may apply. Reply STOP to opt out or HELP for help when texts are available. A restart keyword alone does not enroll you. To request texts again, choose the box on a new booking once your number is eligible.</p>
        </>
      )}
      <p>For help, email <a className="underline" href={"mailto:" + SMS_SUPPORT}>{SMS_SUPPORT}</a>.</p>
      <nav aria-label="Appointment text policies" className="flex flex-wrap gap-4">
        <Link className="inline-flex min-h-11 items-center underline" to={privacy ? SMS_TERMS : SMS_PRIVACY}>
          {privacy ? "SMS Terms" : "SMS Privacy Policy"}
        </Link>
        <Link className="inline-flex min-h-11 items-center underline" to="/">Back to {SMS_BRAND}</Link>
      </nav>
    </main>
  );
}
