# Synapse with the modules the box uses, built by setup.sh on top of
# SYNAPSE_IMAGE from .env.
ARG SYNAPSE_IMAGE
FROM ${SYNAPSE_IMAGE}
# Draupnir's: Synapse asks Draupnir before an invite (or a join) goes
# through, so someone banned for spam can't invite people here.
RUN pip install --no-cache-dir --no-deps synapse-http-antispam==0.5.1
